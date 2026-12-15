--!strict
-- Turns a round's presentation events into a timed list of visual and sound cues (A10). Owner: A.
-- Pure, so it is tested outside Roblox; src/client/Presentation/SpellEffects.luau plays the cues.
-- Cues only show what the server already decided. They never change the battle.

local CombatTypes = require("../CombatTypes")
local Fizzle = require("./Fizzle")
local Glyphs = require("./Glyphs")
local SpellConfig = require("../Spells/SpellConfig")
local SchoolConfig = require("../Spells/SchoolConfig")

type PresentationEvent = CombatTypes.PresentationEvent

-- Projectile: flies from caster to target. Strike: falls from the sky onto each target hit.
-- Shield: bubble on the target. Impact: hit flash. Burn: flames flare. Defeated: target fades. Pass: small puff.
-- Rune (A29, P10f): the caster draws their school's glyph (Glyphs.luau) in the air before the spell takes effect.
-- Heal (A31): a column of green light and rising motes. Status (A31): a freeze, charm or weakness lands (or a frozen
-- participant loses its turn); `status` says which.
export type EffectKind =
	"Projectile"
	| "Strike"
	| "Shield"
	| "Impact"
	| "Fizzle" -- P13: a broken charge's fizzle pop on its caster (FizzleFx), no glyph
	| "Burn"
	| "Defeated"
	| "Pass"
	| "Rune"
	| "Heal"
	| "Status"

export type PlanOptions = {
	reduceMotion: boolean?, -- the player's "reduce motion" setting: runes appear whole instead of being drawn
}

export type Cue = {
	at: number, -- seconds after the batch arrives
	effect: EffectKind,
	template: string?, -- AssetRegistry key of the VFX template; nil = no template needed
	fromId: string?,
	toId: string,
	color: string, -- Palette name
	scale: number,
	duration: number,
	sound: string?, -- AssetRegistry key; skipped while the sound has no asset id
	rune: string?, -- Rune cues: the school whose glyph is drawn (Glyphs.BySchool)
	drawSeconds: number?, -- Rune cues: when the spell goes off (raise, trace, completion; 0 = shown whole); the rest of
	-- `duration` is the release and recovery (P10f: Glyphs.phases)
	tier: number?, -- Rune cues: the spell's power tier (Glyphs.tierOf: 1 basic to 4 boss-level)
	status: string?, -- Status cues: "Freeze", "Charm", "Weakness", "Dispel" (G35), "Mark" (G36), "Taunt" (G37), "Reflect" (G38), "Energy" (G39), "Shatter" (G40), "Regen" (G41), "Interrupt" (G43), "Revive" (G44), "Bond" or "Vitality" (P5)
	resisted: boolean?, -- Status cues: a freeze that didn't take
	pulse: boolean?, -- Status and Burn cues: a status already on someone acts (a frozen turn lost, a burn burns...)
	aura: boolean?, -- A batch 6: the cue is about a lasting status on its target (StatusFx flares or forms its aura)
	look: string?, -- A (VFX overhaul): the spell's signature look (SpellLooks); nil = the plain effect
	power: number?, -- with `look`: the spell's energy cost, so bigger spells get bigger spectacle
	phase: number?, -- A batch 7: BossSurge cues: the phase the boss entered (its school: TelegraphArt.phaseSchool)
	event: number?, -- P8e: the index of the event the cue shows (the battle camera films each event's beats)
	fizzle: boolean?, -- P13: Rune cues: the cast fails (Fizzle): the glyph falls apart and nothing manifests
}

export type Visual = {
	effect: "Projectile" | "Strike" | "Shield" | "Heal", -- A batch 4: a Heal visual lands on its allies with no flight
	template: string,
	scale: number,
	travel: number, -- seconds from cast to impact (0 for strikes and shields)
	sound: string,
	look: string?, -- A (VFX overhaul): signature look played by SpellLooks for its cast, flight and impact
	ownStatus: boolean?, -- A batch 4: the look also plays the status the spell places (or its revive), from the caster
}

local EffectPlan = {}

-- One visual per spell. Every spell in SpellConfig needs an entry (tested).
EffectPlan.Visuals = table.freeze({
	-- P17: the wand (BattleRules.Wand): a small, quick spark of no school.
	wand_spark = table.freeze({
		look = "WandSpark",
		effect = "Projectile",
		template = "VfxEmberProjectile", -- only if the look fails
		scale = 0.6,
		travel = 0.3,
		sound = "SfxImpact",
	}),
	ember_cinder_bolt = table.freeze({
		look = "CinderBolt",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 1,
		travel = 0.45,
		sound = "SfxEmberBolt",
	}),
	ember_flame_serpent = table.freeze({
		look = "FlameSerpent",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 2,
		travel = 0.7,
		sound = "SfxEmberBolt",
	}),
	glacier_frost_lance = table.freeze({
		look = "FrostLance",
		effect = "Projectile",
		template = "VfxGlacierProjectile",
		scale = 1,
		travel = 0.35,
		sound = "SfxFrostLance",
	}),
	glacier_crystal_barrier = table.freeze({
		look = "CrystalBarrier",
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1,
		travel = 0,
		sound = "SfxFrostLance",
	}),
	tempest_static_strike = table.freeze({
		look = "StaticStrike",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1,
		travel = 0,
		sound = "SfxStaticCast",
	}),
	tempest_thunder_drake = table.freeze({
		look = "ThunderDrake",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1.8,
		travel = 0,
		sound = "SfxStaticCast",
	}),
	-- G27 spells (placeholder looks from the same templates; A batches 1-3 gave the Ember, Glacier and Tempest ones
	-- signature looks).
	ember_kindle = table.freeze({
		look = "Kindle",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.7,
		travel = 0.4,
		sound = "SfxEmberBolt",
	}),
	ember_inferno_wyrm = table.freeze({
		look = "InfernoWyrm",
		effect = "Strike", -- falls on every enemy, like Thunder Drake
		template = "VfxEmberProjectile",
		scale = 2.2,
		travel = 0,
		sound = "SfxEmberBolt",
	}),
	glacier_hailstorm = table.freeze({
		look = "Hailstorm",
		effect = "Strike",
		template = "VfxGlacierProjectile",
		scale = 1.5,
		travel = 0,
		sound = "SfxFrostLance",
	}),
	glacier_glacial_bastion = table.freeze({
		look = "GlacialBastion",
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1.2,
		travel = 0,
		sound = "SfxFrostLance",
	}),
	-- A batch 3: an orb that drifts over (it was a strike from above).
	tempest_ball_lightning = table.freeze({
		look = "BallLightning",
		effect = "Projectile",
		template = "VfxEmberProjectile", -- tinted Tempest purple when played
		scale = 0.7,
		travel = 0.55,
		sound = "SfxStaticCast",
	}),
	-- G29 spells (A31 looks). A small spark flies to the target; then the Heal or Status cue plays on it (see plan:
	-- Healed, StatusApplied), and the status's aura stays on it (StatusFx).
	ember_stoke = table.freeze({
		look = "Stoke",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.55,
		travel = 0.4,
		sound = "SfxEmberBolt",
	}),
	ember_hearthfire = table.freeze({
		look = "Hearthfire",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.55,
		travel = 0.4,
		sound = "SfxEmberBolt",
	}),
	glacier_rime_shackle = table.freeze({
		look = "RimeShackle",
		effect = "Projectile",
		template = "VfxGlacierProjectile",
		scale = 1.2,
		travel = 0.45,
		sound = "SfxFrostLance",
	}),
	tempest_static_hex = table.freeze({
		look = "StaticHex",
		effect = "Projectile",
		template = "VfxEmberProjectile", -- tinted Tempest purple when played
		scale = 0.8,
		travel = 0.4,
		sound = "SfxStaticCast",
	}),
	-- G35: lightning from above after the shield shatters (Dispelled plays first).
	tempest_spellbreaker = table.freeze({
		look = "Spellbreaker",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1.1,
		travel = 0,
		sound = "SfxStaticCast",
	}),
	-- G36: a small ember bolt; the mark's brackets close in after it lands.
	ember_wildfire_mark = table.freeze({
		look = "WildfireMark",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.7,
		travel = 0.4,
		sound = "SfxEmberBolt",
	}),
	-- G37: a shield like Glacial Bastion; the taunt's shockwave plays after it.
	glacier_frozen_guard = table.freeze({
		look = "FrozenGuard",
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1.2,
		travel = 0,
		sound = "SfxFrostLance",
	}),
	-- G38: a shield; the mirror's look plays after it.
	glacier_mirror_ice = table.freeze({
		look = "MirrorIce",
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1,
		travel = 0,
		sound = "SfxFrostLance",
	}),
	-- G39: its strike and charge play on the EnergyGained event (plan); this entry gives its look, color and sound.
	tempest_storm_charge = table.freeze({
		look = "StormCharge",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 0.6,
		travel = 0,
		sound = "SfxStaticCast",
	}),
	-- G41: a warm ember drifts to the ally like Hearthfire; the glow settles in after it.
	ember_kindled_heart = table.freeze({
		look = "KindledHeart",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.5,
		travel = 0.5,
		sound = "SfxEmberBolt",
	}),
	-- G43: lightning cracks down on the enemy; the stun crackles round its head after the hit.
	tempest_thunderclap = table.freeze({
		look = "Thunderclap",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 0.9,
		travel = 0,
		sound = "SfxStaticCast",
	}),
	-- G44: an ember arcs to the fallen ally; the rebirth plays on the Revived event.
	ember_phoenix_rite = table.freeze({
		look = "PhoenixRite",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.8,
		travel = 0.5,
		sound = "SfxEmberBolt",
	}),
	-- P3: a heavy strike; it hits as one Damage event, doubled or not.
	tempest_chain_surge = table.freeze({
		look = "ChainSurge",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1.3,
		travel = 0,
		sound = "SfxStaticCast",
	}),
	-- P3: a spark at each enemy (the strike plays on each Mark it places, plan); the mark's brackets close in after it.
	tempest_conductive_mark = table.freeze({
		look = "ConductiveMark",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 0.5,
		travel = 0,
		sound = "SfxStaticCast",
	}),
	-- P5 Verdant: the Ember bolt template, tinted emerald, for its spells; heals use the usual green column. A batch 4:
	-- every Verdant spell has its own look; its blows whip (Wind Blade) and its gifts chime (Bloom).
	verdant_natures_touch = table.freeze({
		look = "NaturesTouch",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.8,
		travel = 0.45,
		sound = "SfxWindBlade",
	}),
	-- P9: cleanses.
	verdant_purify = table.freeze({
		look = "Purify",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.45,
		travel = 0.5,
		sound = "SfxBloom",
	}),
	-- P14: Steady Roots borrows Purify's look until it has its own.
	verdant_steady_roots = table.freeze({
		look = "Purify",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.45,
		travel = 0.5,
		sound = "SfxBloom",
	}),
	ember_purifying_flame = table.freeze({
		look = "PurifyingFlame",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.55,
		travel = 0.4,
		sound = "SfxEmberBolt",
	}),
	glacier_winters_grace = table.freeze({
		look = "WintersGrace",
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1,
		travel = 0,
		sound = "SfxFrostLance",
	}),
	verdant_bloom = table.freeze({
		look = "Bloom",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.5,
		travel = 0.5,
		sound = "SfxBloom",
	}),
	verdant_renewal = table.freeze({
		look = "Renewal",
		ownStatus = true, -- the saplings are the regrowth landing
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.45,
		travel = 0.5,
		sound = "SfxBloom",
	}),
	verdant_life_bond = table.freeze({
		look = "LifeBond",
		ownStatus = true, -- the vine between them is the bond
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 0.9,
		travel = 0,
		sound = "SfxBloom",
	}),
	-- A batch 4: the canopy spreads over the allies while the rune is drawn and its light falls on each, so nothing flies.
	verdant_sanctuary = table.freeze({
		look = "Sanctuary",
		effect = "Heal",
		template = "VfxEmberProjectile",
		scale = 0.6,
		travel = 0,
		sound = "SfxBloom",
	}),
	-- A batch 4: the treant rises behind the enemy while the rune is drawn and its fist comes down (a strike).
	verdant_ancient_guardian = table.freeze({
		look = "AncientGuardian",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 2,
		travel = 0,
		sound = "SfxWindBlade",
	}),
	verdant_rebirth = table.freeze({
		look = "Rebirth",
		ownStatus = true, -- the lotus is the revive
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.8,
		travel = 0.5,
		sound = "SfxBloom",
	}),
	-- P6 Zephyr; A batch 5: its own looks. Its spells launch with the Wind Blade sound (SfxCastZephyr has no asset).
	-- The boost, the hex, the stun and the wards they place land in their look, and a ward plays in it again when it
	-- takes a hit (wardSpells); the Momentum they build keeps its own look. The wards place no shield, so "Shield" here
	-- plays nothing of its own.
	zephyr_wind_blade = table.freeze({
		look = "WindBlade",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.7,
		travel = 0.4,
		sound = "SfxWindBlade",
	}),
	zephyr_tailwind = table.freeze({
		look = "Tailwind",
		ownStatus = true, -- the wind at their back is the boost landing
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.5,
		travel = 0.5,
		sound = "SfxWindBlade",
	}),
	zephyr_headwind = table.freeze({
		look = "Headwind",
		ownStatus = true, -- the gale in their face is the hex landing
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.6,
		travel = 0.45,
		sound = "SfxWindBlade",
	}),
	zephyr_wind_veil = table.freeze({
		look = "WindVeil",
		ownStatus = true, -- the veil
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 0.9,
		travel = 0,
		sound = "SfxWindBlade",
	}),
	zephyr_cyclone = table.freeze({
		look = "Cyclone",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1.1,
		travel = 0,
		sound = "SfxWindBlade",
	}),
	zephyr_deflection = table.freeze({
		look = "Deflection",
		ownStatus = true, -- the wheel of wind
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1,
		travel = 0,
		sound = "SfxWindBlade",
	}),
	zephyr_gale_force = table.freeze({
		look = "GaleForce",
		ownStatus = true, -- the stun: their spell torn from their grasp
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.9,
		travel = 0.35,
		sound = "SfxWindBlade",
	}),
	zephyr_sky_sovereign = table.freeze({
		look = "SkySovereign",
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 2,
		travel = 0.6,
		sound = "SfxWindBlade",
	}),
	-- A batch 3: the Stormbound Colossus's storm breaks in its own look (it borrowed Thunder Drake's).
	enemy_stormbreak = table.freeze({
		look = "Stormbreak",
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1.8,
		travel = 0,
		sound = "SfxStaticCast",
	}),
} :: { [string]: Visual })

-- Pauses between beats, in seconds.
EffectPlan.Timing = table.freeze({
	AfterImpact = 0.35,
	-- P10e (external playtest: an enemy's cast straight after yours played while the camera was still swinging
	-- over): a pause before every cast but the round's first, which the camera uses to reach the next caster.
	BeforeCast = 0.6,
	AfterShield = 0.5,
	AfterBurnFlare = 0.15,
	AfterDefeat = 0.6,
	AfterPass = 0.25,
	ImpactSeconds = 0.4,
	ShieldSeconds = 0.8,
	StrikeSeconds = 0.3,
	BurnSeconds = 0.6,
	DefeatSeconds = 1,
	PassSeconds = 0.5,
	-- P10f: the cast itself (raise, trace, completion, release, recovery) is timed by Glyphs.phases, by school and tier.
	RuneQuickSeconds = 0.25, -- reduce motion: the glyph shows whole for a moment before the spell
	HealSeconds = 1, -- A31: the green column and rising motes
	AfterHeal = 0.45,
	StatusSeconds = 0.9, -- A31: ice erupts, embers spiral up, the hex ring slams down
	ResistedSeconds = 0.5, -- A31: the ice cracks and falls apart
	FrozenSeconds = 0.6, -- A31: a frozen participant's ice shivers as its turn is lost
	AfterStatus = 0.4,
	ShatterSeconds = 0.3, -- G40: the shatter's ice closes over the flames before it bursts and the damage lands
	ReviveSeconds = 1.4, -- G44: the rebirth pillar
})

-- G29: the color of each status's looks (Palette names).
EffectPlan.StatusColors = table.freeze({
	Freeze = "Glacier",
	Charm = "Ember",
	Weakness = "Tempest",
	Mark = "Ember", -- G36
	Taunt = "Glacier", -- G37
	Reflect = "Glacier", -- G38
	Regen = "Health", -- G41
	Interrupt = "Tempest", -- G43
	Bond = "Verdant", -- P5
	Vitality = "Verdant", -- P5
	Focused = "Gold", -- P14 (P16: its own aura, StatusFx shapes.Focused; P17: gold)
	Momentum = "Zephyr", -- P6
	Evade = "Zephyr", -- P6
	Deflect = "Zephyr", -- P6
} :: { [string]: string })

-- G40, P7: how each reaction (ReactionConfig) shows on its target: a StatusVisuals one-off look and its color, played
-- only if its signature look (A batch 7: ReactionLooks, "Reaction" .. id) can't be.
EffectPlan.ReactionLooks = table.freeze({
	ThermalShatter = { status = "Shatter", color = "Glacier" },
	Overcharge = { status = "Energy", color = "Tempest" },
	Stormguard = { status = "Energy", color = "Glacier" },
	LivingBastion = { status = "Regen", color = "Glacier" },
	Wildfire = { status = "Energy", color = "Ember" }, -- P7b
	Thunderstorm = { status = "Energy", color = "Zephyr" }, -- P7b
	SecondWind = { status = "Regen", color = "Zephyr" }, -- P7b
} :: { [string]: { status: string, color: string } })
local ReactionLooks = EffectPlan.ReactionLooks

EffectPlan.MaxCues = 40 -- performance budget: anything past this in one batch is dropped

-- A spell's visual; enemy spells (G33) borrow the one of the player spell they look like. A spell with neither
-- falls back to its school's attack look (P4), so a new school's spells show something before they get their own.
function EffectPlan.visualOf(spellId: string): Visual?
	local visual = EffectPlan.Visuals[spellId]
	if visual then
		return visual
	end
	local spell = SpellConfig.ById[spellId]
	if spell and spell.looksLike then
		return EffectPlan.Visuals[spell.looksLike]
	end
	local school = if spell then SchoolConfig.ById[spell.school] else nil
	if not school then
		return nil
	end
	return {
		effect = school.attack.effect,
		template = school.attack.template,
		scale = 1,
		travel = if school.attack.effect == "Projectile" then 0.5 else 0,
		sound = school.sound,
	}
end

-- A (VFX overhaul): a spell's signature look and how big to play it (its energy cost), or nil.
local function lookOf(spellId: string?): (string?, number?)
	local visual = if spellId then EffectPlan.visualOf(spellId) else nil
	if not (visual and visual.look) then
		return nil, nil
	end
	local spell = SpellConfig.ById[spellId :: string]
	return visual.look, if spell then math.max(spell.cost, 1) else 1
end

-- A batch 5: a ward that takes a hit plays in the look of the spell that places it (the first spell whose effects do):
-- Wind Veil's veil turns the spell aside, Deflection's wheel throws it onto another enemy.
local wardSpells: { [string]: string } = {}
for _, spell in SpellConfig.All do
	for _, effect in spell.effects do
		if (effect.kind == "Evade" or effect.kind == "Deflect") and not wardSpells[effect.kind] then
			wardSpells[effect.kind] = spell.id
		end
	end
end

-- A batch 5: a school's charge meter (Verdant's Vitality, Zephyr's Momentum) filling as a spell lands keeps its own
-- look, even when the spell's look owns the statuses it places.
local resources: { [string]: boolean } = {}
for _, school in SchoolConfig.All do
	if school.resource then
		resources[school.resource.id] = true
	end
end

local function schoolColor(spellId: string?): string
	local spell = if spellId then SpellConfig.ById[spellId] else nil
	return if spell then spell.school else "Burn"
end

-- Whether a spell hits for damage (A batch 3: a strike spell that doesn't strikes on the statuses it places instead).
local function dealsDamage(spell: SpellConfig.Spell): boolean
	for _, effect in spell.effects do
		if effect.kind == "Damage" then
			return true
		end
	end
	return false
end

-- Returns the cues, when the last one ends, and (U23) for each event, the second its effect lands: a hit when the
-- impact flashes, a heal or status when its look plays, a cast once the spell has flown. The battle screen changes
-- health, statuses and the log at those moments, not when the batch arrives.
function EffectPlan.plan(events: { PresentationEvent }, options: PlanOptions?): ({ Cue }, number, { number })
	local reduceMotion = options ~= nil and options.reduceMotion == true
	local T = EffectPlan.Timing
	local cues: { Cue } = {}
	local landsAt: { number } = {}
	local t = 0
	local current = 0 -- P8e: the event being planned
	local function add(cue: Cue)
		if #cues < EffectPlan.MaxCues then
			cue.event = current
			table.insert(cues, cue)
		end
	end

	local lastSpellId: string? = nil -- P9: the spell whose effects are playing (for its school color)
	local lastCasterId: string? = nil
	-- A batches 2-3: shields, energy, dispels and marks gained now are the cast spell's own (not a reaction's).
	local ownEffects = false
	-- A batch 4: the look a status (or revive) landing now plays in, when the cast spell's look owns it.
	local function ownStatusLook(): (string?, number?)
		if not ownEffects then
			return nil, nil
		end
		local look, power = lookOf(lastSpellId)
		local visual = if look then EffectPlan.visualOf(lastSpellId :: string) else nil
		if visual and visual.ownStatus then
			return look, power
		end
		return nil, nil
	end
	for index, event in events do
		current = index
		local landed: number? = nil
		if event.kind == "Reaction" then
			ownEffects = false -- a shield after a reaction (Living Bastion) is the reaction's, not the spell's
		end
		if event.kind == "SpellCast" then
			lastSpellId = event.spellId
			lastCasterId = event.casterId
			ownEffects = true
			local spell = SpellConfig.ById[event.spellId]
			local look, power = lookOf(event.spellId)
			if t > 0 then
				t += T.BeforeCast
			end
			if spell then
				local tier = Glyphs.tierOf(event.spellId)
				local phases = Glyphs.phases(spell.school, tier)
				local draw = if reduceMotion then 0 else phases.draw
				add({
					at = t,
					effect = "Rune",
					fromId = event.casterId,
					toId = event.targetId,
					color = spell.school,
					scale = 1,
					duration = if reduceMotion
						then T.RuneQuickSeconds + phases.release + phases.recovery
						else draw + phases.release + phases.recovery,
					tier = tier,
					rune = spell.school,
					drawSeconds = draw,
					look = look,
					power = power,
				})
				t += if reduceMotion then T.RuneQuickSeconds else draw
			end
			local visual = EffectPlan.visualOf(event.spellId)
			if visual and visual.effect == "Projectile" then
				add({
					at = t,
					effect = "Projectile",
					template = visual.template,
					fromId = event.casterId,
					toId = event.targetId,
					color = schoolColor(event.spellId),
					scale = visual.scale,
					duration = visual.travel,
					sound = visual.sound,
					look = look,
					power = power,
				})
				t += visual.travel
			end
		elseif event.kind == "Damage" then
			local visual = if event.spellId then EffectPlan.visualOf(event.spellId) else nil
			local color = schoolColor(event.spellId)
			local look, power = lookOf(event.spellId)
			if visual and visual.effect == "Strike" then
				add({
					at = t,
					effect = "Strike",
					template = visual.template,
					fromId = event.sourceId,
					toId = event.targetId,
					color = color,
					scale = visual.scale,
					duration = T.StrikeSeconds,
					sound = visual.sound,
					look = look,
					power = power,
				})
				t += T.StrikeSeconds
			end
			add({
				at = t,
				effect = "Impact",
				template = "VfxImpact",
				fromId = event.sourceId,
				toId = event.targetId,
				color = color,
				scale = if event.amount >= 200 then 1.6 elseif event.amount >= 100 then 1.2 else 1,
				duration = T.ImpactSeconds,
				sound = if event.absorbed > 0 and event.amount == 0 then "SfxShieldBreak" else "SfxImpact",
				look = look,
				power = power,
			})
			landed = t
			t += T.AfterImpact
		elseif event.kind == "ShieldGained" then
			-- A batch 2: a shield spell's own shield forms in its signature look, sent from its caster with its sound.
			local look, power = nil, nil
			if ownEffects then
				look, power = lookOf(lastSpellId)
			end
			local visual = if look then EffectPlan.visualOf(lastSpellId :: string) else nil
			add({
				at = t,
				effect = "Shield",
				template = "VfxGlacierShield",
				fromId = if look then lastCasterId else nil,
				toId = event.targetId,
				color = "Glacier",
				scale = 1,
				duration = T.ShieldSeconds,
				sound = if visual then visual.sound else "SfxCastGlacier",
				look = look,
				power = power,
			})
			landed = t
			t += T.AfterShield
		elseif event.kind == "Healed" then
			local look, power = lookOf(event.spellId)
			add({
				at = t,
				effect = "Heal",
				fromId = event.sourceId,
				toId = event.targetId,
				color = "Health",
				scale = 1,
				duration = T.HealSeconds,
				look = look,
				power = power,
			})
			landed = t
			t += T.AfterHeal
		elseif
			event.kind == "StatusTick"
			and event.status == "Interrupt"
			and event.spellId
			and SpellConfig.ById[event.spellId]
		then
			-- P13: the stunned caster starts their spell and it fizzles (Fizzle): the glyph begins, sputters and falls
			-- apart in its school's matter, with nothing after it. Shorter than a cast. The stun flares as it pops.
			local spell = SpellConfig.ById[event.spellId]
			if t > 0 then
				t += T.BeforeCast
			end
			local seconds = if reduceMotion then Fizzle.ReducedSeconds else Fizzle.Seconds
			local pop = if reduceMotion then Fizzle.ReducedPopAt else Fizzle.PopAt
			add({
				at = t,
				effect = "Rune",
				fromId = event.targetId,
				toId = event.targetId,
				color = spell.school,
				scale = 1,
				duration = seconds,
				tier = Glyphs.tierOf(event.spellId),
				rune = spell.school,
				drawSeconds = if reduceMotion then 0 else Fizzle.PopAt,
				fizzle = true,
			})
			add({
				at = t + pop,
				effect = "Status",
				toId = event.targetId,
				color = "Tempest",
				scale = 1,
				duration = T.FrozenSeconds,
				status = "Interrupt",
				pulse = true,
				aura = true,
			})
			landed = t + pop
			t += seconds
		elseif event.kind == "StatusTick" and event.status == "Interrupt" then
			-- G43: the stunned enemy's spell fizzles in a puff of violet smoke (a server that doesn't name the spell).
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = "Tempest",
				scale = 1,
				duration = T.FrozenSeconds,
				status = "Interrupt",
				pulse = true,
				aura = true,
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "StatusTick" and event.status == "Freeze" then
			-- G29: frozen, the turn is lost: the ice shivers and chips fly (A31).
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = "Glacier",
				scale = 1,
				duration = T.FrozenSeconds,
				status = "Freeze",
				pulse = true,
				aura = true,
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "StatusTick" and event.status == "Reflect" then
			-- G38: the mirror flashes on the one who was hit; the reflected hit (the next Damage event) lands a beat later.
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = "Glacier",
				scale = 1,
				duration = T.StatusSeconds,
				status = "Reflect",
				pulse = true,
				aura = true,
			})
			landed = t
			t += T.AfterBurnFlare
		elseif
			event.kind == "StatusTick"
			and (event.status == "Momentum" or event.status == "Evade" or event.status == "Deflect")
		then
			-- P6: Momentum spent as the spell goes, or a ward takes the hit (a miss, or the throw onto another enemy); A batch
			-- 5: a ward does it in its spell's look (Momentum spent stays plain).
			local look, power = lookOf(wardSpells[event.status])
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = "Zephyr",
				scale = 1,
				duration = T.StatusSeconds,
				status = event.status,
				pulse = true,
				aura = true,
				look = look,
				power = power,
			})
			landed = t
			t += T.AfterBurnFlare
		elseif
			event.kind == "StatusTick"
			and (event.status == "Bond" or event.status == "Vitality" or event.status == "Focused")
		then
			-- P5: a Life Bond shares a hit (the partner's Damage event follows), or Vitality is spent as the spell goes.
			-- P16: Focused shrugs off an interrupt (P17: its gold ward flares and dissipates).
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = if event.status == "Focused" then "Gold" else "Verdant",
				scale = 1,
				duration = T.StatusSeconds,
				status = event.status,
				pulse = true,
				aura = true,
			})
			landed = t
			t += T.AfterBurnFlare
		elseif event.kind == "StatusTick" and event.status == "Mark" then
			-- G36: the mark goes off as the hit lands (the Damage event right after), so no extra pause.
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = "Ember",
				scale = 1,
				duration = T.StatusSeconds,
				status = "Mark",
				pulse = true,
				aura = true,
			})
			landed = t
		elseif event.kind == "StatusApplied" and EffectPlan.StatusColors[event.status] then
			-- G29: freeze, charm or weakness lands (A31 looks); a resisted freeze cracks and falls apart in grey.
			local resisted = (event.status == "Freeze" or event.status == "Interrupt") and event.turns == 0 -- G43
			-- A batch 3: a strike spell that only places a status (Conductive Mark) strikes each target first, in its
			-- look; with no damage there is no Damage event for its strike to play on.
			local caster = SpellConfig.ById[lastSpellId or ""]
			local look, power = lookOf(lastSpellId)
			local visual = if look then EffectPlan.visualOf(lastSpellId :: string) else nil
			if ownEffects and caster and visual and visual.effect == "Strike" and not dealsDamage(caster) then
				add({
					at = t,
					effect = "Strike",
					template = visual.template,
					fromId = lastCasterId,
					toId = event.targetId,
					color = caster.school,
					scale = visual.scale,
					duration = T.StrikeSeconds,
					sound = visual.sound,
					look = look,
					power = power,
				})
				t += T.StrikeSeconds
			end
			-- A batch 4: a regrowth or bond the spell's look owns grows in it, from the caster (A batch 5: not the caster's
			-- school charges it builds).
			local own, ownPower = ownStatusLook()
			if resources[event.status] then
				own, ownPower = nil, nil
			end
			add({
				at = t,
				effect = "Status",
				fromId = if own then lastCasterId else nil,
				toId = event.targetId,
				color = if resisted then "Mist" else EffectPlan.StatusColors[event.status],
				scale = 1,
				duration = if resisted then T.ResistedSeconds else T.StatusSeconds,
				status = event.status,
				resisted = resisted,
				aura = true,
				look = own,
				power = ownPower,
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "StatusApplied" or event.kind == "StatusTick" then
			if event.status == "Burn" then
				add({
					at = t,
					effect = "Burn",
					template = "VfxBurn",
					toId = event.targetId,
					color = "Burn",
					scale = 1,
					duration = T.BurnSeconds,
					pulse = event.kind == "StatusTick",
					aura = true,
				})
				landed = t
				t += T.AfterBurnFlare
			end
		elseif event.kind == "Revived" then
			-- G44: a pillar of fire rises from the ally's dais and they stand back up in it; A batch 4: a revive the
			-- spell's look owns (Rebirth's lotus) plays in it instead.
			local own, ownPower = ownStatusLook()
			add({
				at = t,
				effect = "Status",
				fromId = if own then lastCasterId else nil,
				toId = event.targetId,
				color = "Ember",
				scale = 1,
				duration = T.ReviveSeconds,
				status = "Revive",
				look = own,
				power = ownPower,
			})
			landed = t
			t += T.ReviveSeconds
		elseif event.kind == "Reaction" and ReactionLooks[event.reaction] then
			-- G40, P7: the reaction's look on the target; its damage or shield (the next event) lands with it. A batch 7:
			-- each reaction has its own look blending its two schools.
			local look = ReactionLooks[event.reaction]
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = look.color,
				scale = 1,
				duration = T.StatusSeconds,
				status = look.status,
				look = `Reaction{event.reaction}`,
			})
			landed = t
			t += T.ShatterSeconds
		elseif event.kind == "EnergyGained" and event.amount > 0 then
			-- G39: a small bolt strikes the charged ally, then lightning motes spiral into them. A batch 3: the spell's own
			-- charge leaps from its caster in its look.
			local look, power = nil, nil
			if ownEffects then
				look, power = lookOf(lastSpellId)
			end
			local visual = if look then EffectPlan.visualOf(lastSpellId :: string) else nil
			add({
				at = t,
				effect = "Strike",
				template = "VfxTempestStrike",
				fromId = if look then lastCasterId else nil,
				toId = event.targetId,
				color = "Tempest",
				scale = 0.6,
				duration = T.StrikeSeconds,
				sound = if visual then visual.sound else "SfxCastTempest",
				look = look,
				power = power,
			})
			t += T.StrikeSeconds
			add({
				at = t,
				effect = "Status",
				toId = event.targetId,
				color = "Tempest",
				scale = 1,
				duration = T.StatusSeconds,
				status = "Energy",
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "Joined" or event.kind == "Reinforced" then
			-- P12: a wizard who walked in arrives on their seal in a burst of gold; an enemy joining them in its own.
			add({
				at = t,
				effect = "Status",
				toId = event.participantId,
				color = if event.kind == "Joined" then "Gold" else "Verdant",
				scale = 1.2,
				duration = T.StatusSeconds,
				status = if event.kind == "Joined" then "Energy" else "Regen",
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "BossPhase" or event.kind == "Summoned" then
			-- P9: the boss surges (a power flare on it), or a summoned enemy sprouts on its dais (leaves rising). A batch 7:
			-- the surge has its own look in the phase's school.
			add({
				at = t,
				effect = "Status",
				toId = event.participantId,
				color = if event.kind == "BossPhase" then "Tempest" else "Verdant",
				scale = if event.kind == "BossPhase" then 1.6 else 1,
				duration = T.StatusSeconds,
				status = if event.kind == "BossPhase" then "Energy" else "Regen",
				look = if event.kind == "BossPhase" then "BossSurge" else nil,
				phase = if event.kind == "BossPhase" then event.phase else nil,
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "ChargeBroken" then
			-- P9: a broken charge fizzles out. P13: in its school's matter, with the FIZZLE! (FizzleFx), no glyph.
			local spell = SpellConfig.ById[event.spellId]
			add({
				at = t,
				effect = "Fizzle",
				toId = event.casterId,
				color = if spell then spell.school else "Tempest",
				scale = 1.2,
				duration = Fizzle.BrokenSeconds,
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "ChargeStarted" then
			-- P9: power gathers on the enemy (its school's charge look).
			local spell = SpellConfig.ById[event.spellId]
			add({
				at = t,
				effect = "Status",
				toId = event.casterId,
				color = if spell then spell.school else "Tempest",
				scale = 1.2,
				duration = T.StatusSeconds,
				status = "Energy",
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "Cleansed" and (event.burns > 0 or event.weakness > 0 or event.freeze) then
			-- P9: a bright wash lifts the burns and hex off (the regrowth look, in the caster's school color), or the spell's
			-- own cleanse where its signature look has one (A batch 2: Winter's Grace quenches them in frost and steam).
			local caster = SpellConfig.ById[lastSpellId or ""]
			local look, power = lookOf(lastSpellId)
			add({
				at = t,
				effect = "Status",
				fromId = event.sourceId,
				toId = event.targetId,
				color = if caster then caster.school else "Verdant",
				scale = 1,
				duration = T.StatusSeconds,
				status = "Regen",
				look = look,
				power = power,
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "Dispelled" and (event.shield > 0 or event.charm > 0) then
			-- G35: the shield and boost shatter into violet shards; A batch 3: Spellbreaker's own lance cracks them.
			local look, power = nil, nil
			if ownEffects then
				look, power = lookOf(lastSpellId)
			end
			add({
				at = t,
				effect = "Status",
				fromId = if look then lastCasterId else nil,
				toId = event.targetId,
				color = "Tempest",
				scale = 1,
				duration = T.StatusSeconds,
				status = "Dispel",
				look = look,
				power = power,
			})
			landed = t
			t += T.AfterStatus
		elseif event.kind == "Defeated" then
			add({
				at = t,
				effect = "Defeated",
				toId = event.participantId,
				color = "Mist",
				scale = 1,
				duration = T.DefeatSeconds,
			})
			landed = t
			t += T.AfterDefeat
		elseif event.kind == "Passed" then
			add({
				at = t,
				effect = "Pass",
				toId = event.participantId,
				color = "Mist",
				scale = 1,
				duration = T.PassSeconds,
			})
			landed = t
			t += T.AfterPass
		end
		landsAt[index] = landed or t
	end

	local finish = t
	for _, cue in cues do
		finish = math.max(finish, cue.at + cue.duration)
	end
	return cues, finish, landsAt
end

-- U23: the server never waits longer than this for clients to show a round. P10g: 45 (was 20): with 2.5 s casts a
-- busy round of six or seven casts runs past 20 s, and planning would start under it.
EffectPlan.MaxPlaybackSeconds = 45

-- How long clients take to show these events at full motion (U23). The server adds it to the next deadline.
function EffectPlan.playbackSeconds(events: { PresentationEvent }): number
	local _, finish = EffectPlan.plan(events)
	return math.min(finish, EffectPlan.MaxPlaybackSeconds)
end

return table.freeze(EffectPlan)
