--!strict
-- P8a: card inspection text.
local ReactionConfig = require("../src/shared/Spells/ReactionConfig")
local SpellConfig = require("../src/shared/Spells/SpellConfig")
local SpellDetails = require("../src/shared/Spells/SpellDetails")
local SchoolConfig = require("../src/shared/Spells/SchoolConfig")
local StatusIcons = require("../src/shared/Art/StatusIcons")
local CardTheme = require("../src/shared/Art/CardTheme")
local CardArt = require("../src/shared/Art/CardArt")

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
		T.truthy(
			contains(details.teamUps, "Sets off Wildfire: needs a burn someone else put on the target, not fanned yet"),
			"Wildfire"
		)
		T.truthy(contains(details.teamUps, "Sets up Second Wind for a Verdant spell"), "Second Wind")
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
		T.truthy(contains(serpent.teamUps, "Sets up Thermal Shatter for a Glacier spell"), "shatter setup")
		local barrier = SpellDetails.describe(SpellConfig.get("glacier_crystal_barrier") :: SpellConfig.Spell)
		T.truthy(contains(barrier.teamUps, "Sets up Stormguard for a Tempest spell"), "stormguard setup")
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
	-- P8f: card rows come from the effects' own numbers, for every player and enemy spell.
	T.test("P8f: every effect kind gives a card row; every row icon is on the sheet", function()
		local spell = SpellConfig.All[1]
		for _, effect in EVERY_KIND do
			local probe = table.clone(spell)
			probe.effects = { effect }
			T.truthy(#SpellDetails.rows(probe) >= 1, `{effect.kind} has no card row`)
		end
		for _, kind in SpellDetails.RowIcons do
			T.truthy(
				StatusIcons.Slots[kind] ~= nil or StatusIcons.CardSlots[kind] ~= nil,
				`row icon {kind} is not on a sheet`
			)
		end
	end)

	T.test("P8f: every card's numbers match its spell", function()
		local function numbers(effect: any): { number }
			local out = {}
			for _, field in { "min", "max", "amount", "percent", "damagePerTurn", "healPerTurn", "afflictedBonus" } do
				if effect[field] then
					table.insert(out, effect[field])
				end
			end
			if effect.kind == "Taunt" then
				table.insert(out, effect.rounds + 1)
			end
			return out
		end
		for _, list in { SpellConfig.All, SpellConfig.Enemy } do
			for _, spell in list do
				local rows = SpellDetails.rows(spell)
				local texts = {}
				for _, r in rows do
					table.insert(texts, r.value .. " " .. r.label)
				end
				local all = " " .. table.concat(texts, " | ") .. " "
				for _, effect in spell.effects do
					for _, n in numbers(effect) do
						T.truthy(
							string.find(all, `%f[%d]{n}%f[%D]`) ~= nil,
							`{spell.id}: {effect.kind} {n} not on the card: {all}`
						)
					end
				end
				if spell.momentum then
					T.truthy(string.find(all, `+{spell.momentum} Momentum`, 1, true) ~= nil, `{spell.id}: Momentum`)
				end
				T.truthy(#rows >= #spell.effects, `{spell.id}: fewer rows than effects`)
			end
		end
	end)

	T.test("P8f: the five prototype cards read as their spells say", function()
		local function read(id: string): string
			local spell = SpellConfig.get(id)
			assert(spell, id)
			local texts = {}
			for _, r in SpellDetails.rows(spell) do
				table.insert(texts, `{r.icon or "-"} {r.value} {r.label}{if r.conditional then "*" else ""}`)
			end
			return table.concat(texts, " | ")
		end
		T.equal(read("ember_cinder_bolt"), "IntentAttack 70–90 Damage")
		T.equal(read("glacier_frozen_guard"), "Shield 150 Shield | Taunt 2 Taunt rounds")
		T.equal(read("zephyr_headwind"), "Weakness −20% Next hit | Delayed −2 2 rounds | Momentum +1 Momentum")
		T.equal(read("verdant_bloom"), "IntentHeal 140 Heal")
		T.equal(read("tempest_chain_surge"), "IntentAttack 130–150 Damage | Vulnerable +50% If afflicted*")
		local headwind = SpellConfig.get("zephyr_headwind")
		assert(headwind, "headwind")
		local names = {}
		for _, t in SpellDetails.teamUps(headwind) do
			table.insert(names, `{t.name}:{t.role}`)
		end
		T.equal(table.concat(names, ", "), "Thunderstorm:SetsUp, Second Wind:SetsUp")
	end)

	T.test("P8f: team-up tags match the inspection's team-up lines and never promise", function()
		for _, spell in SpellConfig.All do
			local tags = SpellDetails.teamUps(spell)
			T.equal(#tags, #SpellDetails.describe(spell).teamUps, spell.id)
			for _, t in tags do
				-- P10p: each says what it needs (setting off) or what has to follow (setting up), never that it will.
				local says = if t.role == "SetsOff" then "needs " else "when a "
				T.equal(string.sub(t.need, 1, #says), says, `{spell.id} {t.id}: says what it depends on`)
				T.truthy(t.uses ~= "", `{spell.id} {t.id}: says what it does to its setup`)
				T.truthy(string.find(t.result, "percent", 1, true) == nil, `{spell.id} {t.id}: number filled in`)
			end
		end
	end)

	T.test("P8f: every school has a card theme, a target mark per targeting and art (or a placeholder)", function()
		for _, school in SchoolConfig.All do
			local theme = CardTheme.get(school.id)
			T.equal(theme.main, school.color)
			T.truthy(CardTheme.Dress[school.id] ~= nil, `{school.id} has its own dress`)
		end
		T.equal(CardTheme.get("Arcane").ornament, "Rune") -- a school not dressed yet still gets a card
		local ornaments = {}
		for _, dress in CardTheme.Dress do
			T.truthy(not ornaments[dress.ornament], `ornament {dress.ornament} used twice`)
			ornaments[dress.ornament] = true
			T.truthy(dress.motif == nil or StatusIcons.Slots[dress.motif] ~= nil, `motif {dress.motif}`)
		end
		for _, spell in SpellConfig.All do
			T.truthy(CardTheme.Targets[spell.targeting] ~= nil, `{spell.id}: {spell.targeting} has no mark`)
			local art = CardArt.get(spell.id, spell.school)
			T.truthy(art.source == "Placeholder" or art.image ~= nil, spell.id)
		end
		T.equal(#CardArt.missing(SpellConfig.All), #SpellConfig.All) -- no illustrations yet (docs/CARDS.md)
	end)
end
