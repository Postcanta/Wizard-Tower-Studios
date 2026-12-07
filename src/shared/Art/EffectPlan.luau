--!strict
-- Turns a round's presentation events into a timed list of visual and sound cues (A10). Owner: A.
-- Pure, so it is tested outside Roblox; src/client/Presentation/SpellEffects.luau plays the cues.
-- Cues only show what the server already decided. They never change the battle.

local CombatTypes = require("../CombatTypes")
local SpellConfig = require("../Spells/SpellConfig")

type PresentationEvent = CombatTypes.PresentationEvent

-- Projectile: flies from caster to target. Strike: falls from the sky onto each target hit.
-- Shield: bubble on the target. Impact: hit flash. Burn: flames flare. Defeated: target fades. Pass: small puff.
-- Rune (A29): the caster draws their school's rune (Runes.luau) in the air before the spell takes effect.
export type EffectKind = "Projectile" | "Strike" | "Shield" | "Impact" | "Burn" | "Defeated" | "Pass" | "Rune"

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
	rune: string?, -- Rune cues: the school whose rune is drawn (Runes.BySchool)
	drawSeconds: number?, -- Rune cues: time to draw the stroke (0 = shown whole); the rest of `duration` is the fade
}

export type Visual = {
	effect: "Projectile" | "Strike" | "Shield",
	template: string,
	scale: number,
	travel: number, -- seconds from cast to impact (0 for strikes and shields)
	sound: string,
}

local EffectPlan = {}

-- One visual per spell. Every spell in SpellConfig needs an entry (tested).
EffectPlan.Visuals = table.freeze({
	ember_cinder_bolt = table.freeze({
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 1,
		travel = 0.45,
		sound = "SfxCastEmber",
	}),
	ember_flame_serpent = table.freeze({
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 2,
		travel = 0.7,
		sound = "SfxCastEmber",
	}),
	glacier_frost_lance = table.freeze({
		effect = "Projectile",
		template = "VfxGlacierProjectile",
		scale = 1,
		travel = 0.35,
		sound = "SfxCastGlacier",
	}),
	glacier_crystal_barrier = table.freeze({
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1,
		travel = 0,
		sound = "SfxCastGlacier",
	}),
	tempest_static_strike = table.freeze({
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1,
		travel = 0,
		sound = "SfxCastTempest",
	}),
	tempest_thunder_drake = table.freeze({
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 1.8,
		travel = 0,
		sound = "SfxCastTempest",
	}),
	-- G27 spells (placeholder looks from the same templates).
	ember_kindle = table.freeze({
		effect = "Projectile",
		template = "VfxEmberProjectile",
		scale = 0.7,
		travel = 0.4,
		sound = "SfxCastEmber",
	}),
	ember_inferno_wyrm = table.freeze({
		effect = "Strike", -- falls on every enemy, like Thunder Drake
		template = "VfxEmberProjectile",
		scale = 2.2,
		travel = 0,
		sound = "SfxCastEmber",
	}),
	glacier_hailstorm = table.freeze({
		effect = "Strike",
		template = "VfxGlacierProjectile",
		scale = 1.5,
		travel = 0,
		sound = "SfxCastGlacier",
	}),
	glacier_glacial_bastion = table.freeze({
		effect = "Shield",
		template = "VfxGlacierShield",
		scale = 1.2,
		travel = 0,
		sound = "SfxCastGlacier",
	}),
	tempest_ball_lightning = table.freeze({
		effect = "Strike",
		template = "VfxTempestStrike",
		scale = 0.7,
		travel = 0,
		sound = "SfxCastTempest",
	}),
	-- G29 spells (placeholder looks). Buffs and heals show as a burst on the target (see plan: Healed, StatusApplied).
	ember_stoke = table.freeze({
		effect = "Shield",
		template = "VfxBurn",
		scale = 1,
		travel = 0,
		sound = "SfxCastEmber",
	}),
	ember_hearthfire = table.freeze({
		effect = "Shield",
		template = "VfxBurn",
		scale = 1,
		travel = 0,
		sound = "SfxCastEmber",
	}),
	glacier_rime_shackle = table.freeze({
		effect = "Projectile",
		template = "VfxGlacierProjectile",
		scale = 1.2,
		travel = 0.45,
		sound = "SfxCastGlacier",
	}),
	tempest_static_hex = table.freeze({
		effect = "Projectile",
		template = "VfxEmberProjectile", -- tinted Tempest purple when played
		scale = 0.8,
		travel = 0.4,
		sound = "SfxCastTempest",
	}),
} :: { [string]: Visual })

-- Pauses between beats, in seconds.
EffectPlan.Timing = table.freeze({
	AfterImpact = 0.35,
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
	RuneDrawSeconds = 0.9, -- the caster draws the rune; the spell goes off as the stroke ends
	RuneFadeSeconds = 0.4, -- the finished rune flares and fades while the spell flies
	RuneQuickSeconds = 0.25, -- reduce motion: the rune shows whole for a moment before the spell
})

-- G29: the burst color when a status lands (Palette names).
EffectPlan.StatusColors = table.freeze({
	Freeze = "Glacier",
	Charm = "Ember",
	Weakness = "Tempest",
} :: { [string]: string })

EffectPlan.MaxCues = 40 -- performance budget: anything past this in one batch is dropped

local function schoolColor(spellId: string?): string
	local spell = if spellId then SpellConfig.ById[spellId] else nil
	return if spell then spell.school else "Burn"
end

function EffectPlan.plan(events: { PresentationEvent }, options: PlanOptions?): ({ Cue }, number)
	local reduceMotion = options ~= nil and options.reduceMotion == true
	local T = EffectPlan.Timing
	local cues: { Cue } = {}
	local t = 0
	local function add(cue: Cue)
		if #cues < EffectPlan.MaxCues then
			table.insert(cues, cue)
		end
	end

	for _, event in events do
		if event.kind == "SpellCast" then
			local spell = SpellConfig.ById[event.spellId]
			if spell then
				local draw = if reduceMotion then 0 else T.RuneDrawSeconds
				add({
					at = t,
					effect = "Rune",
					fromId = event.casterId,
					toId = event.targetId,
					color = spell.school,
					scale = 1,
					duration = draw + T.RuneFadeSeconds,
					rune = spell.school,
					drawSeconds = draw,
				})
				t += if reduceMotion then T.RuneQuickSeconds else draw
			end
			local visual = EffectPlan.Visuals[event.spellId]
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
				})
				t += visual.travel
			end
		elseif event.kind == "Damage" then
			local visual = if event.spellId then EffectPlan.Visuals[event.spellId] else nil
			local color = schoolColor(event.spellId)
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
			})
			t += T.AfterImpact
		elseif event.kind == "ShieldGained" then
			add({
				at = t,
				effect = "Shield",
				template = "VfxGlacierShield",
				toId = event.targetId,
				color = "Glacier",
				scale = 1,
				duration = T.ShieldSeconds,
				sound = "SfxCastGlacier",
			})
			t += T.AfterShield
		elseif event.kind == "Healed" then
			add({
				at = t,
				effect = "Impact",
				template = "VfxImpact",
				fromId = event.sourceId,
				toId = event.targetId,
				color = "Health",
				scale = 1.2,
				duration = T.ImpactSeconds,
			})
			t += T.AfterImpact
		elseif event.kind == "StatusTick" and event.status == "Freeze" then
			-- G29: frozen, the turn is lost: a frosty puff where it stands.
			add({
				at = t,
				effect = "Pass",
				toId = event.targetId,
				color = "Glacier",
				scale = 1,
				duration = T.PassSeconds,
			})
			t += T.AfterPass
		elseif event.kind == "StatusApplied" and EffectPlan.StatusColors[event.status] then
			-- G29: freeze, charm and weakness: a burst in the status's color (a resisted freeze: a small grey one).
			local resisted = event.status == "Freeze" and event.turns == 0
			add({
				at = t,
				effect = "Impact",
				template = "VfxImpact",
				toId = event.targetId,
				color = if resisted then "Mist" else EffectPlan.StatusColors[event.status],
				scale = if resisted then 0.6 else 1.1,
				duration = T.ImpactSeconds,
			})
			t += T.AfterBurnFlare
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
				})
				t += T.AfterBurnFlare
			end
		elseif event.kind == "Defeated" then
			add({
				at = t,
				effect = "Defeated",
				toId = event.participantId,
				color = "Mist",
				scale = 1,
				duration = T.DefeatSeconds,
			})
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
			t += T.AfterPass
		end
	end

	local finish = 0
	for _, cue in cues do
		finish = math.max(finish, cue.at + cue.duration)
	end
	return cues, finish
end

return table.freeze(EffectPlan)
