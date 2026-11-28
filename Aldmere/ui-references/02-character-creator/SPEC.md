# UI reference set 2: Character creator

The user supplied these screenshots on 2026-11-26. They are Bannerlord screenshots, used as references for **function and flow only**.
Aldmere's version must be original: its own cultures, attribute and skill names, backstory text, sigils and frame art.
The art style is classic Roblox blocky (see DECISIONS.md), so the realistic face and body tools are adapted to fit it.

The character creator follows set 01's flow (New Campaign → animatic → creator, or Sandbox → creator).
Players who bought the 50-Robux "own avatar" option skip or replace the Appearance step (OPEN Q1).

## Shared layout (every step)
- **Right panel:** a tall stone-frame panel with the step title at the top, a prompt line, the options list, then a back-arrow
  button (bottom-left) and a green **Next** button (bottom-right). The last step's button reads **Start Game**.
- **Center:** a 3D preview of the character on a stone plinth in a dark void. The preview changes with each step:
  - After Family, the parents are shown together. Childhood and adolescence show the character as a child or teen.
  - From Youth onward, an adult with the gear their background grants, plus their horse.
- **Left column (from the Family step on):** the attribute and skill tracker. There are 6 attributes, plus a 7th naval row*,
  and each attribute has 3 skills. Each skill shows an icon tile and a 5-segment focus bar.
  The attribute header shows its value, and when the current choice adds a point it's highlighted with a "↑" arrow.
  Focus bars gained by the current choice show green segments and a green arrow.
- **Bottom-center text:** the selected option's flavor text, then its rewards in green (for example
  "10 Skill Levels and 1 Focus Point to <Skill A> and <Skill B> / 1 Attribute Point to <Attribute>").

## Steps
1. **Culture** (01): the culture list on the right (name, plus a vignette strip). The selected one gets a gold outline.
   On the left, a large painted vignette of the culture, its name, 3-4 lines of lore, then its culture bonuses
   (green = positive, red = negative). Each culture has 2 positives and 1 negative.
2. **Character Customization** (02): a row of round category tabs: body, face, eyes, nose, mouth, hair, tattoo/markings.
   - Body tab: Gender (two big toggle tiles), Skin Color swatch grid (24 tones), Voice (arrow selector, 1..n, plus a play-sample
     button), Voice Pitch, Height, Weight and Build sliders.
   - A vertical tool strip beside the preview: randomize all, randomize current tab, reset, reset all, undo, redo,
     toggle clothes on/off.
   - Blocky adaptation: height/weight/build map to Roblox body scale values. The face tabs become face decal, hair and beard
     accessory, and color pickers, not morph sliders (OPEN Q2: which body type — R6 blocky or R15 blocky?).
3. **Family** (03): "You were born into a family of…". The options vary by culture. Reference examples: landlord's retainers,
   urban merchants, freeholders, urban artisans, foresters, urban vagabonds, plus naval ones*.
4. **Early Childhood** (04): "As a child you were noted for…": leadership, brawn, attention to detail, aptitude for
   numbers, way with people, skill with horses, (naval*: predicting the weather).
5. **Adolescence** (05): "Like all village children you helped out in the fields. You also…": herded animals, worked
   at the smithy, repaired things, gathered herbs, hunted small game, sold produce at market, (naval*: deckhand).
   The options vary by family type (village vs. urban).
6. **Youth** (06): "...war was never too far away. You…": joined a commander's staff, stood guard with the garrison,
   rode with the scouts, trained with the infantry, joined the skirmishers, served an envoy, (naval*: galley crew).
   This step grants starting equipment matching the choice, shown on the preview (weapon, shield, horse).
7. **Starting Age** (07): 20 / 30 / 40 / 50. Older means more skill but less remaining lifespan. Any leftover points show as
   "N unspent Focus Points / N unspent Attribute Point", spent later on the character screen.
   A small gold emblem appears top-right of the preview (likely the culture icon).
8. **Banner Editor** (08): "Customize your personal banner by choosing your clan's sigil". A scrollable sigil grid
   (5 columns), a Size slider, a Background Color swatch row (8), a swap-colors button, and a Sigil Color swatch row (8).
   The preview shows a large waving banner behind the character. Aldmere needs its own original sigil set.
9. **Clan Name** (09): "Choose your family name:". A vertical banner preview and a text field.
   Footer note: "You can change your banner and clan name later on clan screen". The name must go through Roblox text filtering.
10. **Review** (10): an intro line, then "Enter your name" with a text field and a dice button that randomizes the name.
    Below that, a scrollable summary: Culture plus its bonuses, then each life step (Family, Early Childhood, Adolescence,
    Youth, Starting Age) with the chosen option and its rewards, separated by diamond dividers. Back returns to edit.
    The name goes through Roblox text filtering.
11. **Difficulty** (11): "Determine the game difficulty". A scrollable list of arrow selectors:
    - Difficulty Presets (named presets, e.g. an easy one, plus Custom)
    - Friendly Troops Received Damage (e.g. Very Easy -50%)
    - Recruitment Difficulty (e.g. +2 troops)
    - Map Movement Speed (e.g. +10%)
    - Persuasion Difficulty (e.g. +10% success)
    - Combat AI Difficulty
    - Clan Member Battle Death Chance (can disable)
    - Enable Birth and Aging (checkbox)
    - Hero Battle Death Chance (can disable)
    - (the list scrolls, so there may be more)

    Button: **Start Game** → loading screen → campaign starts. Ironman is likely chosen here too (OPEN Q3).

## Data this creator must produce (save schema seed)
name, gender, appearance (body scales, skin color, face/hair/accessory ids, voice, pitch), culture,
backstory choices [family, childhood, adolescence, youth], age, attributes{6}, skills{18}+focus{18},
unspent attribute/focus points, starting gear, horse, banner {sigil, size, bgColor, sigilColor}, clanName, difficulty settings,
ironman flag, campaign settings from set 01 (scenario, start type, modifiers, seed, fastMode).

## Open questions for the user
1. For players who paid 50 Robux to use their own avatar: do they skip the Appearance step, or can they choose it or customize it?
2. Blocky body: R6 (classic 6-part) or R15 blocky? Height/weight/build sliders need R15 body scaling.
3. Where is ironman chosen: on this Difficulty step, or in the set 01 flow?
4. Naval rows and options (the 7th attribute, and the fisherman, fleet and galley backstories) wait on the naval-scope answer from set 01 (Q3).
5. Since the game is blocky, should child and teen previews be a scaled-down character, or skipped (always show the adult)?
