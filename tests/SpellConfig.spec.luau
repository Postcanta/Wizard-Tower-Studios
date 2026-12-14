--!strict
local BattleRules = require("../src/shared/Spells/BattleRules")
local CombatFixtures = require("../src/shared/CombatFixtures")
local ProgressionConfig = require("../src/shared/Progression/ProgressionConfig")
local SpellConfig = require("../src/shared/Spells/SpellConfig")
local BalanceSim = require("./balance/BalanceSim")

local TARGETING = { SingleEnemy = true, AllEnemies = true, SingleAlly = true, AllAllies = true, FallenAlly = true }
local SCHOOLS = require("../src/shared/Spells/SchoolConfig").ById -- P4

local function averageDamage(spell: SpellConfig.Spell): number
	local total = 0
	for _, effect in spell.effects do
		if effect.kind == "Damage" then
			total += (effect.min + effect.max) / 2
		elseif effect.kind == "Burn" then
			total += effect.damagePerTurn * effect.turns
		end
	end
	return total
end

return function(T)
	T.test(
		"the six prototype spells match the contract fixtures; G27 adds five, G29 four, G35 one, G36 one, G37 one, G38 one, G39 one, G41 one, G43 one, G44 one, P3 two, P5 seven, P9 three, P6 eight, P14 two",
		function()
			T.equal(#SpellConfig.All, 44, "spell count")
			T.equal(
				table.concat(BattleRules.Player.PrototypeSpells, ","),
				table.concat(CombatFixtures.SpellIds, ","),
				"prototype deck"
			)
			for _, id in CombatFixtures.SpellIds do
				T.truthy(SpellConfig.get(id), `spell {id}`)
			end
		end
	)

	T.test("every spell is well formed", function()
		for _, spell in SpellConfig.All do
			T.truthy(SCHOOLS[spell.school], `{spell.id} school`)
			T.truthy(TARGETING[spell.targeting], `{spell.id} targeting`)
			T.truthy(#spell.displayName > 0 and #spell.description > 0, `{spell.id} text`)
			T.truthy(spell.cost >= 1 and spell.cost <= BattleRules.Energy.Max, `{spell.id} cost`)
			T.truthy(#spell.effects > 0, `{spell.id} effects`)
			for _, effect in spell.effects do
				if effect.kind == "Damage" then
					T.truthy(effect.min > 0 and effect.min <= effect.max, `{spell.id} damage range`)
				elseif effect.kind == "Shield" then
					T.truthy(effect.amount > 0 and effect.amount <= BattleRules.ShieldCap, `{spell.id} shield`)
				elseif effect.kind == "Burn" then
					T.truthy(effect.damagePerTurn > 0 and effect.turns > 0, `{spell.id} burn`)
				elseif effect.kind == "Heal" then
					T.truthy(effect.amount > 0 and effect.amount < BattleRules.Player.MaxHealth, `{spell.id} heal`)
				elseif effect.kind == "Charm" or effect.kind == "Weaken" or effect.kind == "Trap" then
					T.truthy(effect.percent > 0 and effect.percent < 100, `{spell.id} percent`)
				elseif effect.kind == "Taunt" then
					T.truthy(
						effect.rounds >= 1 and effect.rounds <= 2,
						`{spell.id} taunt rounds (never a lasting lock)`
					)
				elseif effect.kind == "Reflect" then
					T.truthy(effect.amount > 0 and effect.amount <= BattleRules.ShieldCap, `{spell.id} reflect pool`) -- G38
				elseif effect.kind == "Energy" then
					-- G39: more than it costs, but never a full bar at once
					T.truthy(effect.amount > spell.cost and effect.amount < BattleRules.Energy.Max, `{spell.id} energy`)
				elseif effect.kind == "Regen" then
					-- G41: short, and less than half a player's health in all
					T.truthy(effect.turns >= 2 and effect.turns <= 4, `{spell.id} regen rounds`)
					T.truthy(
						effect.healPerTurn * effect.turns < BattleRules.Player.MaxHealth / 2,
						`{spell.id} regen total`
					)
				end
			end
		end
	end)

	T.test("damage spells give similar value per energy", function()
		for _, spell in SpellConfig.All do
			local perEnergy = averageDamage(spell) / spell.cost
			-- A freeze (G29) is worth a lost enemy turn, a dispel (G35) a broken shield and a mark (G36) a bigger next hit,
			-- so their damage is light on purpose.
			local controls = false
			for _, effect in spell.effects do
				controls = controls
					or effect.kind == "Freeze"
					or effect.kind == "Dispel"
					or effect.kind == "Trap"
					or effect.kind == "Interrupt" -- G35, G36, G43
					or (effect.kind == "Damage" and effect.afflictedBonus ~= nil) -- P3: half its worth is the bonus
			end
			if perEnergy > 0 and not controls then
				-- Against one target. Spells that hit every enemy may sit lower: they pay off against packs (G24, G27).
				local floor = if spell.targeting == "AllEnemies" then 60 else 75
				T.truthy(perEnergy >= floor and perEnergy <= 95, `{spell.id} damage per energy {perEnergy}`)
			end
		end
	end)

	T.test("config is read-only", function()
		T.truthy(table.isfrozen(SpellConfig.All), "list")
		T.truthy(table.isfrozen(SpellConfig.All[1]), "spell")
		T.truthy(table.isfrozen(SpellConfig.All[1].effects[1]), "effect")
		T.truthy(table.isfrozen(BattleRules.Enemy.Deck), "enemy deck")
	end)

	T.test("G33: enemies cast only their own spells, which players can never own", function()
		local enemyIds = {}
		for _, spell in SpellConfig.Enemy do
			enemyIds[spell.id] = true
			T.truthy(SpellConfig.ById[spell.id] == spell, `{spell.id} can be looked up`)
			local look = spell.looksLike and SpellConfig.ById[spell.looksLike]
			T.truthy(look and look.school == spell.school, `{spell.id} looks like a player spell of its school`)
			T.equal(ProgressionConfig.Unlocks[spell.id], nil, `{spell.id} never unlocks`)
		end
		for _, spell in SpellConfig.All do
			T.truthy(not enemyIds[spell.id], `{spell.id} is a player spell`)
		end
		for kindId, kind in BattleRules.Enemies do
			for spellId in kind.Deck do
				T.truthy(enemyIds[spellId], `{kindId} casts its own {spellId}`)
			end
		end
	end)

	T.test("enemy deck uses known spells and scales with players", function()
		for spellId, copies in BattleRules.Enemy.Deck do
			T.truthy(SpellConfig.get(spellId), `enemy spell {spellId}`)
			T.truthy(copies >= 1, `enemy copies {spellId}`)
		end
		T.equal(BattleRules.enemyHealth(1), BattleRules.Enemy.BaseHealth, "solo health")
		T.equal(BattleRules.enemyHealth(2), BattleRules.Enemy.BaseHealth + BattleRules.Enemy.HealthPerExtraPlayer)
		-- P11: the third and fourth player add HealthPerPlayerPastTwo.
		local e = BattleRules.Enemy
		T.equal(
			BattleRules.enemyHealth(4),
			e.BaseHealth + e.HealthPerExtraPlayer + 2 * (e.HealthPerPlayerPastTwo :: number)
		)
		local thornling = BattleRules.Enemies.thornling
		T.equal(
			BattleRules.enemyHealth(4, thornling),
			thornling.BaseHealth + 3 * thornling.HealthPerExtraPlayer,
			"nil: as before"
		)
		T.equal(BattleRules.enemyActions(4), 4, "four actions for four players")
		T.equal(BattleRules.enemyActions(1), 1, "solo actions")
		T.equal(BattleRules.enemyActions(2), 2, "duo actions")
	end)

	-- Guard rails, not exact targets: tuning that moves outside these needs a fresh look at balance.
	T.test("simulated battles stay winnable but not trivial, and short", function()
		for playerCount = 1, BattleRules.MaxPlayers do
			local stats = BalanceSim.run(playerCount, 1000, 42)
			-- G31: the prototype deck (2 of every spell) plays like a level-10 deck, and enemies do not grow with level yet
			-- (P9), so two players may reach 93%. See docs/BALANCE.md.
			T.truthy(stats.winRate >= 0.55 and stats.winRate <= 0.93, `{playerCount}p win rate {stats.winRate}`)
			T.truthy(
				stats.averageRounds >= 5 and stats.averageRounds <= 10,
				`{playerCount}p rounds {stats.averageRounds}`
			)
			T.equal(stats.timeouts, 0, `{playerCount}p timeouts`)
		end
	end)
end
