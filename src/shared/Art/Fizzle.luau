--!strict
-- P13: a failed cast (a spell that fizzles), as data. One timeline for every school; each school only changes how the
-- glyph comes apart. Played by GlyphCasting (the caster's wand, glyph and body) and FizzleFx (the burst, the text,
-- the sound); planned by EffectPlan and filmed by CameraPlan. Presentation only: when a spell fizzles is the combat
-- rules' business (G43 Interrupt: Thunderclap, Gale Force; P9 a broken charge).

local Fizzle = {}

-- The cast's beats, in seconds from its start. A basic spell's cast takes 3.35 s (Glyphs.TierPhases); a fizzle is
-- shorter on purpose (about 1.75 s) so it never slows a battle down.
-- stylua: ignore
Fizzle.Phases = table.freeze({
	anticipation = 0.28, -- the wand rises, as for any cast
	trace = 0.5, -- it starts its glyph (TraceShare of it), flickering from FlickerFrom on
	falter = 0.24, -- the glyph sputters, the wand jitters, the caster hesitates
	collapse = 0.14, -- the glyph falls in on itself; at its end the fizzle pops (sound, burst, text)
	flinch = 0.18, -- the wand recoils, the caster flinches back, the free hand comes up
	recovery = 0.42, -- the wand drops in disappointment; back to the idle stance
})
Fizzle.TraceShare = 0.4 -- how much of its glyph a fizzling caster gets through
Fizzle.FlickerFrom = 0.6 -- share of the trace after which the line starts to flicker

local P = Fizzle.Phases
Fizzle.PopAt = P.anticipation + P.trace + P.falter + P.collapse
Fizzle.Seconds = Fizzle.PopAt + P.flinch + P.recovery
Fizzle.ReducedSeconds = 0.9 -- reduce motion: the half glyph shows, dims and puffs out (nothing moves)
Fizzle.ReducedPopAt = 0.35
Fizzle.BrokenSeconds = 0.9 -- a broken charge: the pop alone on the enemy (no glyph: it was already gathering power)

-- The floating word over the caster.
Fizzle.Text = "FIZZLE!"
Fizzle.TextSeconds = 1.1
Fizzle.TextHeight = 3.2 -- studs above the caster's aim point
Fizzle.Shake = 0.22 -- a small jolt of the battle camera at the pop (skipped with reduce motion; scaled by its setting)

-- The sound: one universal fizzle and a layer per school, played so their sputter lands on the pop. Each plays only
-- once its asset id is in AssetRegistry (docs/SOUNDS.md); until then the fizzle is silent. Ids are never made up.
Fizzle.Sound = "SfxFizzle"
Fizzle.SoundLead = 0.25 -- seconds before the pop the sound starts (its brief build-up)

export type SchoolLook = {
	sparks: string, -- hex: the burst from the wand
	smoke: string, -- hex: the puff
	pieces: ("Shard" | "Petal")?, -- VfxKit meshes flung out and falling (ice fragments, wilting leaves)
	pieceColor: string?,
	pieceFade: string?, -- what the pieces turn into as they fall
	fall: number, -- how fast sparks and pieces drop (studs/s^2)
	bolts: number, -- short erratic arcs round the glyph (Tempest)
	ring: boolean, -- a ring blown outward (Zephyr's gust)
	gust: boolean, -- sparks streaming off sideways
	sound: string, -- the school's sound layer (AssetRegistry key)
}

-- Each school keeps its colours (Palette) and its kind of matter.
-- stylua: ignore
Fizzle.Schools = table.freeze({
	-- Burnt embers, orange sparks, dark smoke.
	Ember = table.freeze({ sparks = "#FF8A3D", smoke = "#3B2A24", fall = 9, bolts = 0, ring = false, gust = false, sound = "SfxFizzleEmber" }),
	-- The frost cracks and shatters into small ice fragments.
	Glacier = table.freeze({ sparks = "#BFE8FF", smoke = "#DCEFFA", pieces = "Shard", pieceColor = "#9FD8F5", pieceFade = "#E8F7FF", fall = 14, bolts = 0, ring = false, gust = false, sound = "SfxFizzleGlacier" }),
	-- The charge short-circuits in erratic little arcs.
	Tempest = table.freeze({ sparks = "#C9A6FF", smoke = "#4A3F66", fall = 2, bolts = 4, ring = false, gust = false, sound = "SfxFizzleTempest" }),
	-- The leaves wilt and dissolve into green motes.
	Verdant = table.freeze({ sparks = "#7EDB7A", smoke = "#5D7A4C", pieces = "Petal", pieceColor = "#6BC46A", pieceFade = "#8A7A45", fall = 3, bolts = 0, ring = false, gust = false, sound = "SfxFizzleVerdant" }),
	-- The wind ribbons come undone and scatter in one gust.
	Zephyr = table.freeze({ sparks = "#E6F4F1", smoke = "#B8D8D2", fall = 1, bolts = 0, ring = true, gust = true, sound = "SfxFizzleZephyr" }),
} :: { [string]: SchoolLook })

function Fizzle.look(school: string?): SchoolLook
	return Fizzle.Schools[school or ""] or Fizzle.Schools.Tempest
end

return table.freeze(Fizzle)
