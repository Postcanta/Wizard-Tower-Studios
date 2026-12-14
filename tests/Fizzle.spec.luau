--!strict
-- P13: a spell that fizzles (Fizzle): its timeline, the cues EffectPlan plans for it, nothing after it, the camera
-- holding on its caster, and the log. The rule itself (G43 Interrupt) is CombatRules.spec's.
local AssetRegistry = require("@game/ReplicatedStorage/Shared/Art/AssetRegistry")
local BattleState = require("../src/client/UI/BattleState")
local CameraPlan = require("@game/ReplicatedStorage/Shared/Art/CameraPlan")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local Fizzle = require("@game/ReplicatedStorage/Shared/Art/Fizzle")
local Glyphs = require("@game/ReplicatedStorage/Shared/Art/Glyphs")
local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")

-- Thunderclap stuns E1; E1's Cinder Bolt fizzles; E2's Frost Lance goes ahead.
local function round(): { any }
	return {
		{ kind = "SpellCast", casterId = "P1", spellId = "tempest_thunderclap", targetId = "E1" },
		{
			kind = "Damage",
			targetId = "E1",
			sourceId = "P1",
			spellId = "tempest_thunderclap",
			amount = 45,
			absorbed = 0,
		},
		{ kind = "StatusApplied", targetId = "E1", status = "Interrupt", amount = 0, turns = 1 },
		{ kind = "StatusTick", targetId = "E1", status = "Interrupt", amount = 0, spellId = "enemy_cinder_bolt" },
		{ kind = "SpellCast", casterId = "E2", spellId = "enemy_frost_lance", targetId = "P1" },
		{ kind = "Damage", targetId = "P1", sourceId = "E2", spellId = "enemy_frost_lance", amount = 30, absorbed = 0 },
	}
end

local function fizzles(cues: { EffectPlan.Cue }): { EffectPlan.Cue }
	local out = {}
	for _, cue in cues do
		if cue.fizzle then
			table.insert(out, cue)
		end
	end
	return out
end

return function(T)
	T.test(
		"P13: the fizzle is 1.5-2 s, shorter than any cast; its sound lands on the pop; every school has a look",
		function()
			T.truthy(Fizzle.Seconds >= 1.5 and Fizzle.Seconds <= 2, `{Fizzle.Seconds}`)
			local basic = Glyphs.TierPhases[1]
			local cast = basic.anticipation + basic.trace + basic.completion + basic.release + basic.recovery
			T.truthy(Fizzle.Seconds < cast, "shorter than the quickest successful cast")
			local P = Fizzle.Phases
			T.truthy(Fizzle.SoundLead <= P.falter + P.collapse, "the sound's build-up starts once the glyph sputters")
			T.truthy(Fizzle.TraceShare > 0 and Fizzle.TraceShare < 1)
			T.truthy(Fizzle.ReducedPopAt < Fizzle.ReducedSeconds and Fizzle.ReducedSeconds < Fizzle.Seconds)
			T.truthy(AssetRegistry.get(Fizzle.Sound), "the universal sound is in the asset list")
			for _, name in SchoolConfig.Ids do
				T.truthy(Fizzle.Schools[name], `{name} has a fizzle look`)
			end
			for name, look in Fizzle.Schools do
				T.truthy(AssetRegistry.get(look.sound), `{name}'s sound layer is in the asset list`)
				for _, hex in { look.sparks, look.smoke, look.pieceColor or "#000000", look.pieceFade or "#000000" } do
					T.truthy(string.match(hex, "^#%x%x%x%x%x%x$"), `{name}'s colour {hex}`)
				end
				if look.pieces then
					T.truthy(look.pieceColor and look.pieceFade, `{name}'s pieces have colours`)
				end
			end
			T.equal(Fizzle.Schools.Glacier.pieces, "Shard", "ice fragments")
			T.equal(Fizzle.Schools.Verdant.pieces, "Petal", "leaves")
			T.truthy(Fizzle.Schools.Tempest.bolts > 0, "short-circuit arcs")
			T.truthy(Fizzle.Schools.Zephyr.ring and Fizzle.Schools.Zephyr.gust, "a gust")
		end
	)

	T.test(
		"P13: an interrupted cast plays its school's fizzle on the caster, and nothing of the spell after it",
		function()
			local events = round()
			local cues, finish = EffectPlan.plan(events)
			local list = fizzles(cues)
			T.equal(#list, 1)
			local f = list[1]
			T.truthy(f.effect == "Rune" and f.fromId == "E1" and f.toId == "E1", "on the caster")
			T.equal(f.rune, "Ember", "Cinder Bolt's school")
			T.equal(f.duration, Fizzle.Seconds)
			T.equal(f.look, nil, "no signature look: nothing manifests")
			for _, cue in cues do
				if cue.event == 4 and not cue.fizzle then
					T.truthy(
						cue.effect == "Status" and cue.status == "Interrupt" and cue.pulse,
						"only the stun's flare"
					)
					T.truthy(math.abs(cue.at - (f.at + Fizzle.PopAt)) < 1e-6, "as it pops")
				end
				if cue.fromId == "E1" and not cue.fizzle then
					T.truthy(false, `a {cue.effect} from the fizzled caster`)
				end
			end
			-- The next action waits for the fizzle and the usual pause before a cast.
			for _, cue in cues do
				if cue.effect == "Rune" and cue.fromId == "E2" then
					T.truthy(cue.at >= f.at + Fizzle.Seconds + EffectPlan.Timing.BeforeCast - 1e-6, "after it")
				end
			end
			T.truthy(EffectPlan.playbackSeconds(events) >= f.at + Fizzle.Seconds, "the round's timing counts it")
			T.truthy(finish >= f.at + Fizzle.Seconds)
			-- Reduce motion: the short version, drawn at once.
			local reduced = fizzles((EffectPlan.plan(events, { reduceMotion = true })))
			T.equal(reduced[1].duration, Fizzle.ReducedSeconds)
			T.equal(reduced[1].drawSeconds, 0)
		end
	)

	T.test(
		"P13: fizzles in a row never overlap; a broken charge fizzles in its school; old events keep the puff",
		function()
			local cues = EffectPlan.plan({
				{
					kind = "StatusTick",
					targetId = "E1",
					status = "Interrupt",
					amount = 0,
					spellId = "enemy_cinder_bolt",
				},
				{
					kind = "StatusTick",
					targetId = "E2",
					status = "Interrupt",
					amount = 0,
					spellId = "enemy_frost_lance",
				},
			} :: { any })
			local list = fizzles(cues)
			T.equal(#list, 2)
			T.truthy(list[2].at >= list[1].at + list[1].duration, "one after the other")
			T.equal(list[2].rune, "Glacier")
			local broken = EffectPlan.plan({
				{ kind = "ChargeBroken", casterId = "E1", spellId = "enemy_hollow_slam", reason = "Interrupt" },
			} :: { any })
			T.truthy(broken[1].effect == "Fizzle" and broken[1].toId == "E1" and broken[1].color == "Tempest")
			T.equal(broken[1].duration, Fizzle.BrokenSeconds)
			local old = EffectPlan.plan(
				{ { kind = "StatusTick", targetId = "E1", status = "Interrupt", amount = 0 } } :: { any }
			)
			T.truthy(
				#fizzles(old) == 0 and old[1].status == "Interrupt" and old[1].pulse,
				"no spell named: the G43 puff"
			)
		end
	)

	T.test("P13: the camera holds on the fizzling caster and never cuts to a target", function()
		local events = round()
		local cues, finish = EffectPlan.plan(events)
		local f = fizzles(cues)[1]
		local shots = CameraPlan.plan(events, cues, finish)
		local held = nil
		for _, shot in shots do
			local overlaps = shot.at < f.at + Fizzle.Seconds and shot.at + shot.duration > f.at + 0.05
			if overlaps then
				T.truthy(shot.kind == "Caster" and shot.anchor[1] == "E1", `a {shot.kind} shot during the fizzle`)
				held = shot
			end
		end
		T.truthy(held, "filmed")
		T.equal((held :: any).toward, nil, "no target to face")
	end)

	T.test("P13: the log names the spell that fizzled", function()
		local state = BattleState.new()
		local line = BattleState.describe(
			state,
			{ kind = "StatusTick", targetId = "E1", status = "Interrupt", amount = 0, spellId = "enemy_cinder_bolt" } :: any
		)
		T.truthy(line and string.find(line, "Cinder Bolt fizzles!", 1, true), line)
	end)
end
