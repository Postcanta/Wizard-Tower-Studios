--!strict
-- P8a: card inspection text.
local ReactionConfig = require("../src/shared/Spells/ReactionConfig")
local SpellConfig = require("../src/shared/Spells/SpellConfig")
local SpellDetails = require("../src/shared/Spells/SpellDetails")

local function contains(list: { string }, text: string): boolean
	for _, line in list do
		if line == text then
			return true
		end
	end
	return false
end

-- One of every Effect kind (SpellConfig.Effect), so a new kind without words fails here.
local EVERY_KIND: { SpellConfig.Effect } = {
	{ kind = "Damage", min = 1, max = 2 },
	{ kind = "Shield", amount = 1 },
	{ kind = "Burn", damagePerTurn = 1, turns = 1 },
	{ kind = "Heal", amount = 1 },
	{ kind = "Freeze" },
	{ kind = "Charm", percent = 1 },
	{ kind = "Weaken", percent = 1 },
	{ kind = "Dispel" },
	{ kind = "Trap", percent = 1 },
	{ kind = "Taunt", rounds = 1 },
	{ kind = "Reflect", amount = 1 },
	{ kind = "Energy", amount = 1 },
	{ kind = "Regen", healPerTurn = 1, turns = 1 },
	{ kind = "Interrupt" },
	{ kind = "Revive", percent = 1 },
	{ kind = "Cleanse" },
	{ kind = "Haste", amount = 1, rounds = 1 },
	{ kind = "Delay", amount = 1, rounds = 1 },
	{ kind = "Evade", rounds = 0 },
	{ kind = "Deflect", rounds = 0 },
	{ kind = "Bond", percent = 1, rounds = 1 },
}

return function(T)
	T.test("P8a: every spell and every effect kind has inspection text", function()
		local probe = SpellConfig.get("ember_cinder_bolt") :: SpellConfig.Spell
		for _, effect in EVERY_KIND do
			T.truthy(SpellDetails.effectLine(effect, probe), effect.kind)
		end
		for _, spell in SpellConfig.All do
			local details = SpellDetails.describe(spell)
			T.equal(details.title, spell.displayName)
			T.truthy(SpellDetails.TargetText[spell.targeting], `{spell.id} targeting`)
			T.truthy(#details.lines >= #spell.effects, `{spell.id}: a line per effect`)
		end
	end)

	T.test("P8a: Wind Blade reads its cost, targets, damage, Momentum and team-ups", function()
		local details = SpellDetails.describe(SpellConfig.get("zephyr_wind_blade") :: SpellConfig.Spell)
		T.equal(details.header, "Zephyr · 2 energy · One enemy")
		T.truthy(contains(details.lines, "Damage 140-160"), "damage")
		T.truthy(contains(details.lines, "Builds 1 Momentum when it lands"), "momentum")
		T.truthy(contains(details.teamUps, "Sets off Wildfire with an ally's Ember"), "Wildfire")
		T.truthy(contains(details.teamUps, "Sets up Second Wind for an ally's Verdant"), "Second Wind")
		-- Speed only in initiative battles.
		local veil = SpellConfig.get("zephyr_wind_veil") :: SpellConfig.Spell
		T.equal(SpellDetails.describe(veil).header, "Zephyr · 1 energy · One ally or you")
		T.equal(
			SpellDetails.describe(veil, { initiative = true }).header,
			"Zephyr · 1 energy · One ally or you · Fast"
		)
	end)

	T.test("P8a: burns, shields and empowered spells explain themselves", function()
		local serpent = SpellDetails.describe(SpellConfig.get("ember_flame_serpent") :: SpellConfig.Spell)
		T.truthy(contains(serpent.lines, "Burn 70 at the end of each round for 2 rounds"), "burn")
		T.truthy(contains(serpent.teamUps, "Sets up Thermal Shatter for an ally's Glacier"), "shatter setup")
		local barrier = SpellDetails.describe(SpellConfig.get("glacier_crystal_barrier") :: SpellConfig.Spell)
		T.truthy(contains(barrier.teamUps, "Sets up Stormguard for an ally's Tempest"), "stormguard setup")
		local sovereign = SpellDetails.describe(SpellConfig.get("zephyr_sky_sovereign") :: SpellConfig.Spell)
		T.truthy(contains(sovereign.lines, "Spends all your Momentum: +20% per charge"), "empower")
	end)

	T.test("P8a2: card words: every effect kind has them, and every card says it in a few short lines", function()
		local probe = SpellConfig.get("ember_cinder_bolt") :: SpellConfig.Spell
		for _, effect in EVERY_KIND do
			T.truthy(SpellDetails.shortLine(effect, probe), effect.kind)
		end
		for _, spell in SpellConfig.All do
			if not spell.id:match("^enemy_") then
				local face = SpellDetails.face(spell, { initiative = true })
				T.truthy(SpellDetails.ShortTarget[spell.targeting], `{spell.id} targeting`)
				T.truthy(#face.lines >= #spell.effects, `{spell.id}: a line per effect`)
				T.truthy(1 + #face.lines + #face.teamUps <= 6, `{spell.id}: six lines at most`)
				for _, line in face.lines do
					T.truthy(utf8.len(line) :: number <= 34, `{spell.id}: "{line}" is short`)
				end
			end
		end
	end)

	T.test("P8a2: Wind Blade's card: school, targets, damage, Momentum and team-ups in short", function()
		local face = SpellDetails.face(SpellConfig.get("zephyr_wind_blade") :: SpellConfig.Spell)
		T.equal(face.header, "Zephyr · 1 enemy")
		T.truthy(contains(face.lines, "140-160 damage"), "damage")
		T.truthy(contains(face.lines, "+1 Momentum"), "momentum")
		T.truthy(contains(face.teamUps, "Sets off: Wildfire"), "Wildfire")
		T.truthy(contains(face.teamUps, "Sets up: Second Wind"), "Second Wind")
		local guard =
			SpellDetails.face(SpellConfig.get("glacier_frozen_guard") :: SpellConfig.Spell, { initiative = true })
		T.equal(guard.header, "Glacier · Ally or you · Fast")
		T.truthy(contains(guard.lines, "Taunt for 2 rounds"), "taunt: this round and 1 more")
		local serpent = SpellDetails.face(SpellConfig.get("ember_flame_serpent") :: SpellConfig.Spell)
		T.truthy(contains(serpent.lines, "Burn 70 × 2 rounds"), "burn")
	end)

	T.test("P8a: every reaction can be set off and set up by some player spell", function()
		for _, reaction in ReactionConfig.All do
			local trigger, setup = SpellDetails.Triggers[reaction.id], SpellDetails.Setups[reaction.id]
			T.truthy(trigger and setup, `{reaction.id} has rules`)
			local triggers, setups = 0, 0
			for _, spell in SpellConfig.All do
				if not spell.id:match("^enemy_") then
					triggers += if trigger(spell) then 1 else 0
					setups += if setup(spell) then 1 else 0
				end
			end
			T.truthy(triggers > 0 and setups > 0, `{reaction.id}: {triggers} triggers, {setups} setups`)
		end
	end)
end
