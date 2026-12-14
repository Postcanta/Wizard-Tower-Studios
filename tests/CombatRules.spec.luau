--!strict
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local Deck = require("@game/ServerScriptService/Server/Gameplay/Deck")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local EnemyAI = require("@game/ServerScriptService/Server/Gameplay/EnemyAI")

type Battle = Battle.Battle
type Participant = Battle.Participant

-- Rolls always give the minimum (predictable damage); card ids still come out unique.
local function lowRng(): (number, number) -> number
	local counter = 0
	return function(min: number, max: number): number
		if max == 0xFFFFFF then
			counter += 1
			return counter
		end
		return min
	end
end

type Harness = { battle: Battle, batches: { any }, now: number }

local function start(playerCount: number, enemies: { Battle.EnemySpec }?): Harness
	local h: Harness = { batches = {}, now = 0 } :: any
	local players = {}
	for i = 1, playerCount do
		table.insert(players, { id = `P{i}`, displayName = `Player {i}` })
	end
	local noop = function() end
	h.battle = Battle.new({
		battleId = "b1",
		players = players,
		enemies = enemies or { { id = "E1", displayName = "Hollow Sentinel" } },
		rules = CombatRules.new(),
		callbacks = {
			snapshot = noop,
			hand = noop,
			presentation = function(batch)
				table.insert(h.batches, batch)
			end,
		} :: any,
		clock = function()
			return h.now
		end,
		rng = lowRng(),
	})
	Battle.start(h.battle)
	return h
end

local function get(h: Harness, id: string): Participant
	return Battle.participant(h.battle, id) :: Participant
end

-- Puts a specific spell into a player's hand (replacing the first card) and returns its card id.
local function give(h: Harness, id: string, spellId: string): string
	local p = get(h, id)
	p.hand[1] = { cardId = `test-{spellId}-{#p.discard}-{h.battle.round}`, spellId = spellId }
	return p.hand[1].cardId
end

local function castSpell(h: Harness, id: string, spellId: string, targetId: string): string?
	local cardId = give(h, id, spellId)
	h.now += 1
	return Battle.submit(h.battle, id, {
		kind = "Cast",
		battleId = "b1",
		round = h.battle.round,
		cardId = cardId,
		targetId = targetId,
	})
end

local function resolveEvents(h: Harness): { any }
	for i = #h.batches, 1, -1 do
		local first = h.batches[i].events[1]
		if first.kind == "PhaseChanged" and first.phase == "Resolve" then
			return h.batches[i].events
		end
	end
	error("no resolve batch")
end

local function find(events: { any }, kind: string, targetId: string?): any
	for _, event in events do
		if event.kind == kind and (targetId == nil or event.targetId == targetId) then
			return event
		end
	end
	return nil
end

-- Keeps the enemy from acting so a test can look at one player's spell on its own.
local function quietEnemy(h: Harness)
	local enemy = get(h, "E1")
	enemy.energy = 0
	table.clear(enemy.hand)
	table.clear(enemy.deck)
	table.clear(enemy.discard)
	table.clear(enemy.actions) -- P9: it planned when the round started
end

return function(T)
	T.test("setup: health, decks and first hands follow the battle rules", function()
		local h = start(1)
		local p, e = get(h, "P1"), get(h, "E1")
		T.equal(p.health, BattleRules.Player.MaxHealth, "player health")
		T.equal(#p.hand, BattleRules.Player.HandSize, "player hand")
		T.equal(#p.hand + #p.deck, 12, "12-card deck")
		T.equal(p.energy, BattleRules.Energy.Start, "round 1 energy")
		T.equal(e.health, BattleRules.enemyHealth(1), "enemy health")
		T.equal(#e.hand, BattleRules.Enemy.HandSize, "enemy hand")
		local h2 = start(2)
		local e2 = get(h2, "E1")
		T.equal(e2.health, BattleRules.enemyHealth(2), "duo enemy health")
		T.equal(#e2.hand, BattleRules.Enemy.HandSize * 2, "duo enemy hand")
		T.equal(e2.energy, BattleRules.Energy.Start * 2, "duo enemy energy")
	end)

	T.test("energy grows each round up to the cap", function()
		local h = start(1)
		quietEnemy(h)
		local p = get(h, "P1")
		for _ = 1, 6 do
			h.now += 1
			Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b1", round = h.battle.round })
		end
		T.equal(p.energy, BattleRules.Energy.Max, "capped")
	end)

	T.test("drawing reshuffles the discard pile when the deck runs out", function()
		local h = start(1)
		local p = get(h, "P1")
		for _, card in p.deck do
			table.insert(p.discard, card)
		end
		table.clear(p.deck)
		table.insert(p.discard, table.remove(p.hand) :: any)
		table.insert(p.discard, table.remove(p.hand) :: any)
		Deck.drawTo(h.battle, p, BattleRules.Player.HandSize)
		T.equal(#p.hand, BattleRules.Player.HandSize, "hand refilled")
		T.equal(#p.discard, 0, "discard moved to deck")
		T.equal(#p.hand + #p.deck, 12, "no cards lost or made")
	end)

	T.test("casting checks: hand, energy and target", function()
		local h = start(2)
		T.equal(
			Battle.submit(
				h.battle,
				"P1",
				{ kind = "Cast", battleId = "b1", round = 1, cardId = "nope", targetId = "E1" }
			),
			"NotInHand"
		)
		T.equal(castSpell(h, "P1", "tempest_thunder_drake", "E1"), "NotEnoughEnergy", "costs 4, has 2")
		T.equal(castSpell(h, "P1", "ember_cinder_bolt", "P2"), "BadTarget", "damage at an ally")
		T.equal(castSpell(h, "P1", "glacier_crystal_barrier", "E1"), "BadTarget", "shield on the enemy")
		T.equal(castSpell(h, "P1", "glacier_crystal_barrier", "P2"), nil, "shield on an ally is fine")
	end)

	T.test("damage: rolls, pays energy and moves the card to the discard pile", function()
		local h = start(1)
		quietEnemy(h)
		local p, e = get(h, "P1"), get(h, "E1")
		local before = e.health
		T.equal(castSpell(h, "P1", "glacier_frost_lance", "E1"), nil)
		local hit = find(resolveEvents(h), "Damage", "E1")
		local expected = BattleRules.schoolDamage(BattleRules.Enemy, "Glacier", 160) -- the Sentinel is weak to Glacier (G29)
		T.equal(hit.amount, expected, "minimum roll")
		T.equal(e.health, before - expected)
		T.equal(p.discard[#p.discard].spellId, "glacier_frost_lance", "card discarded")
		T.equal(p.energy, BattleRules.Energy.Start - 2 + BattleRules.Energy.PerRound, "paid 2, then round 2 gain")
	end)

	T.test("shields absorb damage first and stop at the cap", function()
		local h = start(1)
		local p = get(h, "P1")
		p.shield = 250
		local lost, absorbed = CombatRules.applyDamage(p, 300)
		T.equal(absorbed, 250)
		T.equal(lost, 50)
		T.equal(p.shield, 0)
		quietEnemy(h)
		T.equal(castSpell(h, "P1", "glacier_crystal_barrier", "P1"), nil)
		T.equal(p.shield, 120)
		p.shield = 250
		h.now += 1
		castSpell(h, "P1", "glacier_crystal_barrier", "P1")
		T.equal(p.shield, BattleRules.ShieldCap, "capped")
		T.equal(find(resolveEvents(h), "ShieldGained", "P1").amount, 50, "reports what was actually gained")
	end)

	T.test("burns tick at the end of each round, then expire", function()
		local h = start(1)
		quietEnemy(h)
		local p, e = get(h, "P1"), get(h, "E1")
		p.energy = 3
		T.equal(castSpell(h, "P1", "ember_flame_serpent", "E1"), nil)
		local events = resolveEvents(h)
		T.truthy(find(events, "StatusApplied", "E1"), "burn applied")
		T.truthy(find(events, "StatusTick", "E1"), "first tick this round")
		T.equal(#e.burns, 1)
		T.equal(e.burns[1].turnsLeft, 1)
		for _ = 1, 1 do
			h.now += 1
			Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b1", round = h.battle.round })
		end
		T.equal(#e.burns, 0, "expired after 2 ticks (G31)")
	end)

	T.test("burn limit replaces the burn with the fewest turns left", function()
		local h = start(1)
		local e = get(h, "E1")
		CombatRules.addBurn(e, 10, 3)
		CombatRules.addBurn(e, 20, 1)
		CombatRules.addBurn(e, 30, 2)
		CombatRules.addBurn(e, 40, 3)
		T.equal(#e.burns, BattleRules.MaxBurnsPerTarget)
		for _, burn in e.burns do
			T.truthy(burn.damagePerTurn ~= 20, "shortest burn replaced")
		end
	end)

	T.test("G25: the burn limit counts per caster, so two Embers keep their own burns", function()
		local h = start(2)
		local e = get(h, "E1")
		for i = 1, BattleRules.MaxBurnsPerTarget do
			CombatRules.addBurn(e, 10 + i, i, "P1")
			CombatRules.addBurn(e, 20 + i, i, "P2")
		end
		T.equal(#e.burns, 2 * BattleRules.MaxBurnsPerTarget, "both players' burns fit")
		CombatRules.addBurn(e, 99, 3, "P1")
		T.equal(#e.burns, 2 * BattleRules.MaxBurnsPerTarget, "P1 at the limit replaces one of their own")
		local p1, p2 = 0, 0
		for _, burn in e.burns do
			T.truthy(burn.damagePerTurn ~= 11, "P1's shortest burn went")
			if burn.casterId == "P1" then
				p1 += 1
			elseif burn.casterId == "P2" then
				p2 += 1
			end
		end
		T.equal(p1, BattleRules.MaxBurnsPerTarget)
		T.equal(p2, BattleRules.MaxBurnsPerTarget, "P2's burns untouched")
	end)

	T.test("G27: Glacial Bastion shields the caster and every ally", function()
		local h = start(2)
		local p = get(h, "P1")
		p.energy = 2
		p.hand[1] = { cardId = "bastion", spellId = "glacier_glacial_bastion" }
		local events = h.battle.rules.resolveCast(
			h.battle,
			p,
			{ kind = "Cast", battleId = "b1", round = 1, cardId = "bastion", targetId = "P1" }
		)
		T.equal(get(h, "P1").shield, 150)
		T.equal(get(h, "P2").shield, 150)
		T.truthy(find(events, "ShieldGained", "P1") and find(events, "ShieldGained", "P2"), "a bubble on each")
		T.equal(get(h, "E1").shield, 0, "not the enemy")
		T.equal(p.energy, 0, "paid once for the whole team")
	end)

	T.test("a spell aimed at someone who fell earlier in the round finds another target", function()
		local h = start(2)
		local events: { any } = {}
		local p1, p2 = get(h, "P1"), get(h, "P2")
		p2.health = 0
		p2.defeated = true
		local enemy = get(h, "E1")
		enemy.hand[1] = { cardId = "e-bolt", spellId = "ember_cinder_bolt" }
		events = h.battle.rules.resolveCast(
			h.battle,
			enemy,
			{ kind = "Cast", battleId = "b1", round = 1, cardId = "e-bolt", targetId = "P2" }
		)
		T.equal(events[1].targetId, "P1", "retargeted to the living player")
		T.equal(p1.health, BattleRules.Player.MaxHealth - 70)
	end)

	T.test("Thunder Drake hits every enemy", function()
		local h = start(1)
		local enemy = get(h, "E1")
		local p = get(h, "P1")
		p.energy = 4
		p.hand[1] = { cardId = "drake", spellId = "tempest_thunder_drake" }
		local events = h.battle.rules.resolveCast(
			h.battle,
			p,
			{ kind = "Cast", battleId = "b1", round = 1, cardId = "drake", targetId = "E1" }
		)
		T.truthy(find(events, "Damage", "E1"), "enemy hit")
		T.equal(enemy.health, BattleRules.enemyHealth(1) - BattleRules.schoolDamage(BattleRules.Enemy, "Tempest", 260))
	end)

	T.test("enemy AI: shields when hurt, otherwise attacks within its energy", function()
		local h = start(2)
		local enemy = get(h, "E1")
		enemy.hand = {
			{ cardId = "a", spellId = "glacier_crystal_barrier" },
			{ cardId = "b", spellId = "glacier_frost_lance" },
			{ cardId = "c", spellId = "tempest_static_strike" },
		}
		enemy.energy = 3
		enemy.health = math.floor(enemy.maxHealth / 3)
		local plan = EnemyAI.plan(h.battle, enemy, 2)
		T.equal(#plan, 2)
		T.equal((plan[1] :: any).cardId, "a", "shield first")
		T.equal((plan[1] :: any).targetId, "E1", "on itself")
		T.equal((plan[2] :: any).cardId, "b", "then the best attack it can still afford")
		T.truthy(string.match((plan[2] :: any).targetId, "^P%d$"), "at a player")

		enemy.health = enemy.maxHealth
		enemy.energy = 0
		local idle = EnemyAI.plan(h.battle, enemy, 2)
		T.equal(#idle, 1)
		T.equal(idle[1].kind, "Pass", "nothing affordable: pass")
	end)

	T.test("disconnected players can't be attacked, their burns pause, and they can't hold off a defeat", function()
		local h = start(2)
		local p1, p2, enemy = get(h, "P1"), get(h, "P2"), get(h, "E1")
		p2.connected = false
		-- The AI never picks them, whatever it rolls.
		enemy.hand = { { cardId = "lance", spellId = "glacier_frost_lance" } }
		for _ = 1, 30 do
			enemy.energy = 2
			local plan = EnemyAI.plan(h.battle, enemy, 1)
			T.equal((plan[1] :: any).targetId, "P1", "never the disconnected player")
		end
		-- A spell already aimed at them goes to someone who is still here.
		enemy.hand[1] = { cardId = "e-bolt", spellId = "ember_cinder_bolt" }
		enemy.energy = 1
		local events = h.battle.rules.resolveCast(
			h.battle,
			enemy,
			{ kind = "Cast", battleId = "b1", round = 1, cardId = "e-bolt", targetId = "P2" }
		)
		T.equal(events[1].targetId, "P1", "retargeted")
		T.equal(p2.health, p2.maxHealth, "the disconnected player is untouched")
		-- Burns wait for them to come back.
		table.insert(p2.burns, { damagePerTurn = 45, turnsLeft = 2 })
		h.battle.rules.endRound(h.battle)
		T.equal(p2.health, p2.maxHealth, "no tick while away")
		T.equal(p2.burns[1].turnsLeft, 2, "burn paused")
		p2.connected = true
		h.battle.rules.endRound(h.battle)
		T.equal(p2.health, p2.maxHealth - 45, "ticks again once back")
		-- With nobody left standing who is still here, the fight is lost.
		p2.connected = false
		p1.health = 0
		T.equal(#Battle.targetable(h.battle, "Players"), 0)
		T.truthy(#Battle.living(h.battle, "Players") == 1, "the away player is still alive")

		-- Through the real battle: P2 drops, P1 falls, the battle ends in a defeat straight away.
		local g = start(2)
		Battle.setConnected(g.battle, "P2", false)
		local q1, foe = get(g, "P1"), get(g, "E1")
		q1.health = 1
		foe.hand = { { cardId = "kill", spellId = "ember_cinder_bolt" } }
		foe.energy = 1
		foe.actions = g.battle.rules.chooseEnemyActions(g.battle, foe) -- P9: enemies plan when planning starts
		g.now += 1
		Battle.submit(g.battle, "P1", { kind = "Pass", battleId = "b1", round = g.battle.round })
		T.equal(g.battle.outcome, "Defeat", "no one here is standing")
		T.equal(get(g, "P2").health, get(g, "P2").maxHealth, "the away player was never hit")
	end)

	T.test("G24: Thornlings have their own health, hand and deck, act once a round and hit softer", function()
		local thornling = BattleRules.Enemies.thornling
		for playerCount = 1, 2 do
			local h = start(playerCount, {
				{ id = "E1", displayName = "Thornling 1", kind = "thornling" },
				{ id = "E2", displayName = "Thornling 2", kind = "thornling" },
			})
			for _, id in { "E1", "E2" } do
				local e = get(h, id)
				T.equal(e.enemyKind, "thornling")
				T.equal(e.maxHealth, BattleRules.enemyHealth(playerCount, thornling))
				T.equal(#e.hand, thornling.HandSize, "one action's hand, whatever the party size")
				T.equal(e.energy, BattleRules.Energy.Start, "one action's energy")
				local copies = 0
				for _, n in thornling.Deck do
					copies += n
				end
				T.equal(#e.hand + #e.deck, copies, "its own deck, not multiplied")
				T.equal(CombatRules.boosted(e, 100), 75, "a quarter softer")
				T.equal(CombatRules.boosted(e, 1), 0, "never below zero")
			end
		end
		T.equal(BattleRules.enemyHealth(1, thornling), 400)
		T.equal(BattleRules.enemyHealth(2, thornling), 650)
		T.equal(BattleRules.enemyActions(2, thornling), 1)
		T.equal(BattleRules.enemyActions(2), 2, "the Sentinel still acts once per player")
	end)

	T.test("full battles finish cleanly with real rules", function()
		for playerCount = 1, 2 do
			for _ = 1, 20 do
				local h = start(playerCount)
				local guard = 0
				while h.battle.phase == "Planning" and guard < 200 do
					guard += 1
					for _, p in h.battle.order do
						if h.battle.phase == "Planning" and p.kind == "Player" and p.health > 0 and #p.actions == 0 then
							h.now += 1
							Battle.submit(h.battle, p.id, { kind = "Pass", battleId = "b1", round = h.battle.round })
						end
					end
				end
				T.equal(h.battle.phase, "Finished", "battle ended")
				T.equal(h.battle.outcome, "Defeat", "passing every round loses")
			end
		end
	end)

	T.test("G29: Hearthfire heals up to max health, never a fallen ally", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		local function pass2()
			Battle.submit(h.battle, "P2", { kind = "Pass", battleId = "b1", round = h.battle.round })
		end
		p1.health = 300
		T.equal(castSpell(h, "P1", "ember_hearthfire", "P1"), nil)
		pass2()
		T.equal(p1.health, 480, "healed 180")
		p2.health = 0
		p1.energy = 2
		h.now += 1
		T.equal(castSpell(h, "P1", "ember_hearthfire", "P2"), "BadTarget", "a fallen ally can't be healed")
		p2.health = p2.maxHealth - 50
		p1.energy = 2
		T.equal(castSpell(h, "P1", "ember_hearthfire", "P2"), nil)
		pass2()
		T.equal(p2.health, p2.maxHealth, "capped at max")
		T.equal(find(resolveEvents(h), "Healed", "P2").amount, 50, "reports what was actually healed")
	end)

	T.test("G29: Stoke charms the next damaging spell once; a shield doesn't use it up", function()
		local h = start(1)
		quietEnemy(h)
		local p, e = get(h, "P1"), get(h, "E1")
		T.equal(castSpell(h, "P1", "ember_stoke", "P1"), nil)
		T.equal(p.charm, 40)
		T.equal(castSpell(h, "P1", "glacier_crystal_barrier", "P1"), nil)
		T.equal(p.charm, 40, "a shield doesn't use the charm")
		p.energy = 2
		local before = e.health
		T.equal(castSpell(h, "P1", "glacier_frost_lance", "E1"), nil)
		local expected = BattleRules.schoolDamage(BattleRules.Enemy, "Glacier", math.floor(160 * 1.4))
		T.equal(before - e.health, expected, "40% more, then the Sentinel's weakness")
		T.equal(p.charm, 0, "used up")
	end)

	T.test("G29: Static Hex weakens the enemy's next damaging spell once", function()
		local h = start(1)
		quietEnemy(h)
		local p, e = get(h, "P1"), get(h, "E1")
		T.equal(castSpell(h, "P1", "tempest_static_hex", "E1"), nil)
		T.equal(e.weakness, 40)
		e.energy = 2
		e.hand[1] = { cardId = "bolt", spellId = "ember_cinder_bolt" }
		local before = p.health
		h.battle.rules.resolveCast(
			h.battle,
			e,
			{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "bolt", targetId = "P1" }
		)
		T.equal(before - p.health, math.floor(70 * 0.6), "40% less")
		T.equal(e.weakness, 0, "used up")
	end)

	T.test("G29: Rime Shackle freezes an enemy for its next round, then it rests a round", function()
		local h = start(2)
		quietEnemy(h)
		local p1, e = get(h, "P1"), get(h, "E1")
		p1.energy = 3
		T.equal(castSpell(h, "P1", "glacier_rime_shackle", "E1"), nil)
		Battle.submit(h.battle, "P2", { kind = "Pass", battleId = "b1", round = h.battle.round })
		T.equal(h.battle.round, 2)
		T.equal(e.frozenRound, 2, "frozen next round")
		local frozen = nil
		for _, status in Battle.snapshot(h.battle).participants[3].statuses do
			frozen = frozen or (status.kind == "Freeze")
		end
		T.truthy(frozen, "the HUD sees it")

		-- Round 2: the Sentinel (two actions with two players) has cards and energy but loses its whole turn.
		e.energy = 4
		e.hand = {
			{ cardId = "b1c", spellId = "ember_cinder_bolt" },
			{ cardId = "b2c", spellId = "ember_cinder_bolt" },
		}
		e.actions = h.battle.rules.chooseEnemyActions(h.battle, e) -- P9: enemies plan when planning starts
		p1.energy = 3
		h.now += 1
		T.equal(castSpell(h, "P1", "glacier_rime_shackle", "E1"), nil)
		Battle.submit(h.battle, "P2", { kind = "Pass", battleId = "b1", round = h.battle.round })
		local events = resolveEvents(h)
		local ticks, hits = 0, 0
		for _, event in events do
			if event.kind == "StatusTick" and event.status == "Freeze" then
				ticks += 1
			elseif event.kind == "Damage" and event.sourceId == "E1" then
				hits += 1
			end
		end
		T.equal(ticks, 1, "one 'frozen' event, however many actions")
		T.equal(hits, 0, "no attacks")
		T.equal(e.energy, 4 + BattleRules.Energy.PerRound * 2, "energy kept (plus round 3 gain)")
		local resisted = find(events, "StatusApplied", "E1")
		T.truthy(
			resisted and resisted.status == "Freeze" and resisted.turns == 0,
			"can't be frozen again straight away"
		)
		T.equal(e.frozenRound, 2, "still the old freeze")
		T.equal(h.battle.round, 3)
		T.truthy(CombatRules.freeze(h.battle, e), "in round 3 (its rest round) it can be frozen for round 4")
		T.equal(e.frozenRound, 4)
		T.truthy(not CombatRules.freeze(h.battle, e), "not twice")
	end)

	T.test("G29: enemies take more damage from their weak schools, players don't", function()
		local thornling = BattleRules.Enemies.thornling
		T.equal(BattleRules.schoolDamage(thornling, "Ember", 100), 110, "brambles burn")
		T.equal(BattleRules.schoolDamage(thornling, "Glacier", 100), 100)
		T.equal(BattleRules.schoolDamage(BattleRules.Enemy, "Tempest", 100), 110)
		T.equal(BattleRules.schoolDamage(nil, "Ember", 100), 100, "players: no strengths")
		local h = start(1, { { id = "E1", displayName = "Thornling", kind = "thornling" } })
		quietEnemy(h)
		local e = get(h, "E1")
		get(h, "P1").energy = 3
		T.equal(castSpell(h, "P1", "ember_flame_serpent", "E1"), nil)
		T.equal(e.burns[1].damagePerTurn, 77, "burns too (70 + 10%)")
	end)

	T.test("G35: Spellbreaker breaks the shield and boost first, then strikes health", function()
		local h = start(1)
		quietEnemy(h)
		local p, e = get(h, "P1"), get(h, "E1")
		p.energy = 2
		e.shield = 120
		e.charm = 40
		local before = e.health
		T.equal(castSpell(h, "P1", "tempest_spellbreaker", "E1"), nil)
		local events = resolveEvents(h)
		local broke = find(events, "Dispelled", "E1")
		T.truthy(broke and broke.shield == 120 and broke.charm == 40, "reports what it broke")
		local hit = find(events, "Damage", "E1")
		T.equal(hit.absorbed, 0, "nothing left to absorb the strike")
		T.truthy(hit.amount >= 88 and hit.amount <= 110, "80-100, +10% (the Sentinel is weak to Tempest)")
		T.equal(e.health, before - hit.amount)
		T.equal(e.shield, 0)
		T.equal(e.charm, 0)
	end)

	T.test("G36: Wildfire Mark hits, then marks; the next spell damage from anyone is bigger once", function()
		local h = start(1)
		quietEnemy(h)
		local p, e = get(h, "P1"), get(h, "E1")
		p.energy = 5
		local before = e.health
		T.equal(castSpell(h, "P1", "ember_wildfire_mark", "E1"), nil)
		T.equal(before - e.health, 30, "its own hit doesn't use the mark (listed after Damage)")
		T.equal(e.mark, 50)
		e.mark = 30
		T.equal(castSpell(h, "P1", "ember_wildfire_mark", "E1"), nil)
		T.equal(e.mark, 50, "a stronger mark replaces a weaker one, and the hit used the old one")
		e.burns = { { damagePerTurn = 20, turnsLeft = 1 } }
		T.equal(castSpell(h, "P1", "glacier_crystal_barrier", "P1"), nil)
		local ticks = resolveEvents(h)
		T.equal(e.mark, 50, "burn ticks don't set it off")
		T.equal(find(ticks, "StatusTick", "E1").status, "Burn", "the burn ticked")
		before = e.health
		T.equal(castSpell(h, "P1", "glacier_frost_lance", "E1"), nil)
		local expected = BattleRules.schoolDamage(BattleRules.Enemy, "Glacier", math.floor(160 * 1.5))
		T.equal(before - e.health, expected, "50% more, then the Sentinel's weakness")
		T.equal(e.mark, 0, "used up")
	end)

	T.test("G37: Frozen Guard shields an ally and draws enemies' single-target attacks this round and next", function()
		local h = start(2)
		local p1, p2, enemy = get(h, "P1"), get(h, "P2"), get(h, "E1")
		p1.health = 100 -- the weakest: the AI would go for them
		p2.energy = 2
		p2.hand[1] = { cardId = "guard", spellId = "glacier_frozen_guard" }
		local applied = h.battle.rules.resolveCast(
			h.battle,
			p2,
			{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "guard", targetId = "P2" }
		)
		T.equal(p2.shield, 150)
		local taunt = find(applied, "StatusApplied", "P2")
		T.truthy(taunt and taunt.status == "Taunt" and taunt.turns == 2, "this round and next")
		-- Planned this round: the AI aims at the taunter, every time.
		enemy.hand = { { cardId = "lance", spellId = "glacier_frost_lance" } }
		for _ = 1, 20 do
			enemy.energy = 2
			T.equal((EnemyAI.plan(h.battle, enemy, 1)[1] :: any).targetId, "P2")
		end
		-- Already aimed elsewhere before the taunt (planned at the start of the round): redirected when it lands.
		enemy.hand[1] = { cardId = "e-bolt", spellId = "ember_cinder_bolt" }
		enemy.energy = 1
		local events = h.battle.rules.resolveCast(
			h.battle,
			enemy,
			{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "e-bolt", targetId = "P1" }
		)
		T.equal(events[1].targetId, "P2", "redirected")
		T.equal(p1.health, 100, "the hurt ally is untouched")
		-- Next round it still holds; the round after it is gone.
		h.battle.round += 1
		T.equal(#Battle.taunting(h.battle, "Players"), 1, "holds next round")
		h.battle.round += 1
		T.equal(#Battle.taunting(h.battle, "Players"), 0, "then wears off")
		-- A taunter who falls or leaves draws nothing.
		h.battle.round -= 1
		p2.connected = false
		T.equal(#Battle.taunting(h.battle, "Players"), 0, "a disconnected taunter can't be attacked")
	end)

	T.test("G37: a taunt doesn't pull spells that hit every foe", function()
		local h = start(2)
		local p1, p2, enemy = get(h, "P1"), get(h, "P2"), get(h, "E1")
		p2.tauntRound = h.battle.round + 1
		enemy.energy = 4
		enemy.hand[1] = { cardId = "drake", spellId = "tempest_thunder_drake" }
		local events = h.battle.rules.resolveCast(
			h.battle,
			enemy,
			{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "drake", targetId = "P1" }
		)
		T.truthy(find(events, "Damage", "P1") and find(events, "Damage", "P2"), "both hit")
		T.truthy(p1.health < p1.maxHealth)
	end)

	T.test(
		"G38: Mirror Ice sends half of each spell hit back until its pool is spent; never twice, never burns",
		function()
			local h = start(1)
			local p, enemy = get(h, "P1"), get(h, "E1")
			p.energy = 2
			p.hand[1] = { cardId = "mirror", spellId = "glacier_mirror_ice" }
			h.battle.rules.resolveCast(
				h.battle,
				p,
				{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "mirror", targetId = "P1" }
			)
			T.equal(p.shield, 100)
			T.equal(p.reflect, 120)
			enemy.shield = 0
			enemy.reflect = 100 -- an enemy mirror must not bounce the reflected hit back again
			local enemyBefore = enemy.health
			local function enemyCasts(spellId: string)
				enemy.energy = 4
				enemy.hand[1] = { cardId = `e-{spellId}`, spellId = spellId }
				return h.battle.rules.resolveCast(
					h.battle,
					enemy,
					{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = `e-{spellId}`, targetId = "P1" }
				)
			end
			-- Cinder Bolt rolls 70, all on the shield: half (35) goes back.
			local events = enemyCasts("enemy_cinder_bolt")
			local tick = find(events, "StatusTick", "P1")
			T.truthy(tick and tick.status == "Reflect" and tick.amount == 35, "reflects 35")
			local back = find(events, "Damage", "E1")
			T.truthy(
				back and back.sourceId == "P1" and back.spellId == nil and back.amount == 35,
				"the caster takes it"
			)
			T.equal(enemy.health, enemyBefore - 35)
			T.equal(enemy.reflect, 100, "reflected damage is never reflected again")
			T.equal(p.reflect, 85)
			-- Frost Lance rolls 160: half is 80, so 5 is left; the next hit only sends those 5.
			enemyCasts("enemy_frost_lance")
			T.equal(p.reflect, 5)
			events = enemyCasts("enemy_frost_lance")
			T.equal(find(events, "StatusTick", "P1").amount, 5, "capped by the pool")
			T.equal(p.reflect, 0)
			T.equal(enemy.health, enemyBefore - 35 - 80 - 5)
			-- Burn ticks don't set it off.
			p.reflect = 50
			p.burns = { { damagePerTurn = 40, turnsLeft = 1 } }
			h.battle.rules.endRound(h.battle)
			T.equal(p.reflect, 50, "burns don't reflect")
		end
	)

	T.test("G39: Storm Charge gives an ally 3 energy at once, never past the max", function()
		local h = start(2)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		local function charge(targetId: string)
			p1.energy = 1
			p1.hand[1] = { cardId = `charge-{targetId}`, spellId = "tempest_storm_charge" }
			return h.battle.rules.resolveCast(h.battle, p1, {
				kind = "Cast",
				battleId = "b1",
				round = h.battle.round,
				cardId = `charge-{targetId}`,
				targetId = targetId,
			})
		end
		p2.energy = 2
		local events = charge("P2")
		T.equal(p2.energy, 5, "the ally gains 3")
		T.equal(p1.energy, 0, "the caster paid 1")
		T.equal(find(events, "EnergyGained", "P2").amount, 3)
		p2.energy = BattleRules.Energy.Max - 1
		events = charge("P2")
		T.equal(p2.energy, BattleRules.Energy.Max, "capped")
		T.equal(find(events, "EnergyGained", "P2").amount, 1, "reports what it actually gave")
		charge("P1")
		T.equal(p1.energy, 3, "on itself: pays 1, gains 3")
	end)

	T.test(
		"G40: Thermal Shatter: a Glacier hit on a burning target ends every burn and lands 125% of what was left",
		function()
			local h = start(2)
			quietEnemy(h)
			local p1, e = get(h, "P1"), get(h, "E1")
			e.burns = {
				{ damagePerTurn = 70, turnsLeft = 2, casterId = "P2" }, -- an ally's Flame Serpent
				{ damagePerTurn = 30, turnsLeft = 1, casterId = "P2" },
			}
			local function cast(spellId: string, targetId: string)
				p1.energy = 3
				p1.hand[1] = { cardId = `c-{spellId}-{#e.burns}`, spellId = spellId }
				return h.battle.rules.resolveCast(h.battle, p1, {
					kind = "Cast",
					battleId = "b1",
					round = h.battle.round,
					cardId = `c-{spellId}-{#e.burns}`,
					targetId = targetId,
				})
			end
			-- A Glacier spell that deals no damage, and an Ember hit, leave the burns alone.
			T.equal(find(cast("glacier_crystal_barrier", "P1"), "Reaction"), nil)
			T.equal(find(cast("ember_cinder_bolt", "E1"), "Reaction"), nil)
			T.equal(#e.burns, 2)
			local before = e.health
			local events = cast("glacier_frost_lance", "E1")
			local reaction = find(events, "Reaction", "E1")
			T.truthy(reaction and reaction.reaction == "ThermalShatter" and reaction.sourceId == "P1", "reported")
			local burst
			for _, event in events do
				if event.kind == "Damage" and event.reaction == "ThermalShatter" then
					burst = event
				end
			end
			T.truthy(burst and burst.spellId == nil, "its own damage event")
			T.equal(burst.amount, math.floor((70 * 2 + 30) * 1.25), "125% of the 170 left, no school strength")
			T.equal(#e.burns, 0, "every burn is gone")
			local hit = BattleRules.schoolDamage(BattleRules.Enemy, "Glacier", 160)
			T.equal(before - e.health, hit + burst.amount)
			-- Nothing burning: no reaction.
			T.equal(find(cast("glacier_frost_lance", "E1"), "Reaction"), nil)
		end
	)

	T.test("G41: Kindled Heart heals 80 at each round's end for 3 rounds, after burns, never past max", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		local function heart(targetId: string)
			p1.energy = 2
			p1.hand[1] = { cardId = `heart-{targetId}`, spellId = "ember_kindled_heart" }
			return h.battle.rules.resolveCast(h.battle, p1, {
				kind = "Cast",
				battleId = "b1",
				round = h.battle.round,
				cardId = `heart-{targetId}`,
				targetId = targetId,
			})
		end
		p2.health = 300
		local applied = find(heart("P2"), "StatusApplied", "P2")
		T.truthy(applied and applied.status == "Regen" and applied.amount == 80 and applied.turns == 3)
		p2.burns = { { damagePerTurn = 40, turnsLeft = 1 } }
		local events = h.battle.rules.endRound(h.battle)
		local burnAt, healAt
		for i, event in events do
			if event.kind == "Damage" and event.targetId == "P2" then
				burnAt = i
			elseif event.kind == "Healed" and event.targetId == "P2" then
				healAt = i
				T.equal(event.amount, 80)
			end
		end
		T.truthy(burnAt and healAt and burnAt < healAt, "burns first, then the heal")
		T.equal(p2.health, 300 - 40 + 80)
		T.equal((p2.regen :: any).turnsLeft, 2)
		-- A weaker one doesn't replace it; never past max health.
		p2.regen = { healPerTurn = 80, turnsLeft = 2 }
		p2.health = p2.maxHealth - 10
		h.battle.rules.endRound(h.battle)
		T.equal(p2.health, p2.maxHealth, "capped")
		T.equal((p2.regen :: any).turnsLeft, 1)
		h.battle.rules.endRound(h.battle)
		T.equal(p2.regen, nil, "gone after its last round")
		-- A bigger one replaces a nearly spent one; a fallen ally isn't healed.
		p2.regen = { healPerTurn = 80, turnsLeft = 1 }
		heart("P2")
		T.equal((p2.regen :: any).turnsLeft, 3, "the fresh one heals more in all")
		p2.health = 0
		h.battle.rules.endRound(h.battle)
		T.equal(p2.health, 0, "a fallen ally isn't healed")
	end)

	T.test(
		"G43: Thunderclap makes the enemy's next spell this round fizzle; freezes and interrupts share one rest",
		function()
			local h = start(1)
			local p, enemy = get(h, "P1"), get(h, "E1")
			local function clap()
				p.energy = 3
				p.hand[1] = { cardId = `clap-{h.battle.round}`, spellId = "tempest_thunderclap" }
				return h.battle.rules.resolveCast(h.battle, p, {
					kind = "Cast",
					battleId = "b1",
					round = h.battle.round,
					cardId = `clap-{h.battle.round}`,
					targetId = "E1",
				})
			end
			local function enemyCasts()
				enemy.energy = 1
				enemy.hand = { { cardId = `bolt-{h.battle.round}`, spellId = "enemy_cinder_bolt" } }
				return h.battle.rules.resolveCast(h.battle, enemy, {
					kind = "Cast",
					battleId = "b1",
					round = h.battle.round,
					cardId = `bolt-{h.battle.round}`,
					targetId = "P1",
				})
			end
			local applied = find(clap(), "StatusApplied", "E1")
			T.truthy(applied and applied.status == "Interrupt" and applied.turns == 1, "took")
			local fizzled = enemyCasts()
			T.equal(#fizzled, 1)
			T.truthy(fizzled[1].kind == "StatusTick" and fizzled[1].status == "Interrupt", "its spell fizzles")
			T.equal(fizzled[1].spellId, "enemy_cinder_bolt", "P13: names the spell that fizzled")
			T.equal(enemy.energy, 0, "P14: the fizzled spell spends its energy")
			T.equal(#enemy.hand, 0, "P14: and its card")
			T.equal(p.health, p.maxHealth, "nothing landed")
			T.truthy(find(enemyCasts(), "Damage", "P1"), "only one action: the next one goes ahead")
			-- Next round it is resting: no second interrupt, and no freeze for the round after either.
			h.battle.round += 1
			T.equal(find(clap(), "StatusApplied", "E1").turns, 0, "shrugged off while resting")
			T.truthy(find(enemyCasts(), "Damage", "P1"), "acts normally")
			T.equal(CombatRules.freeze(h.battle, enemy), true, "a freeze for the round after is fine again")
			-- A frozen enemy can't be interrupted the round after its freeze either.
			h.battle.round += 2
			T.equal(find(clap(), "StatusApplied", "E1").turns, 0, "resting from the freeze")
			h.battle.round += 1
			T.equal(find(clap(), "StatusApplied", "E1").turns, 1, "rested: it takes again")
		end
	)

	T.test("G44: Phoenix Rite brings a fallen ally back once, with 30% health and a clean slate", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		local function intent(targetId: string): any
			p1.energy = 4
			p1.hand[1] = { cardId = `rite-{targetId}`, spellId = "ember_phoenix_rite" }
			return {
				kind = "Cast",
				battleId = "b1",
				round = h.battle.round,
				cardId = `rite-{targetId}`,
				targetId = targetId,
			}
		end
		T.equal(h.battle.rules.checkCast(h.battle, p1, intent("P2")), "BadTarget", "nobody has fallen")
		T.equal(h.battle.rules.checkCast(h.battle, p1, intent("P1")), "BadTarget", "never on yourself")
		p2.health = 0
		p2.defeated = true
		p2.burns = { { damagePerTurn = 40, turnsLeft = 2 } }
		p2.shield, p2.charm = 50, 40
		T.equal(h.battle.rules.checkCast(h.battle, p1, intent("P2")), nil, "a fallen ally can be chosen")
		local events = h.battle.rules.resolveCast(h.battle, p1, intent("P2"))
		local revived = find(events, "Revived", "P2")
		T.truthy(revived and revived.sourceId == "P1", "reported")
		T.equal(revived.health, math.floor(BattleRules.Player.MaxHealth * 0.3))
		T.equal(p2.health, revived.health)
		T.truthy(not p2.defeated and p2.revived, "back in the fight, once")
		T.truthy(#p2.burns == 0 and p2.shield == 0 and p2.charm == 0, "clean slate")
		T.equal(p1.energy, 0, "paid")
		-- Once per battle: falling again, they can't be brought back.
		p2.health = 0
		p2.defeated = true
		T.equal(h.battle.rules.checkCast(h.battle, p1, intent("P2")), "BadTarget", "only once")
		-- A rite whose ally is no longer there to save costs nothing.
		p2.revived = false
		p2.connected = false
		T.equal(#h.battle.rules.resolveCast(h.battle, p1, intent("P2")), 0, "nothing to do")
		T.equal(p1.energy, 4, "not paid")
	end)

	T.test("P3: Chain Surge hits 50% harder on an afflicted enemy; Conductive Mark marks every enemy", function()
		local h = start(1)
		local p, enemy = get(h, "P1"), get(h, "E1")
		local n = 0
		local function cast(spellId: string): { any }
			n += 1
			p.energy = 2
			p.hand[1] = { cardId = `c{n}`, spellId = spellId }
			return h.battle.rules.resolveCast(h.battle, p, {
				kind = "Cast",
				battleId = "b1",
				round = h.battle.round,
				cardId = `c{n}`,
				targetId = "E1",
			})
		end
		local function surge(): number
			enemy.health = enemy.maxHealth
			return find(cast("tempest_chain_surge"), "Damage", "E1").amount
		end
		local plain = surge()
		T.truthy(plain >= 130 and plain <= 150, `plain {plain}`)
		local afflictions = {
			burning = function()
				enemy.burns = { { damagePerTurn = 10, turnsLeft = 2, casterId = "P1" } }
			end,
			frozen = function()
				enemy.frozenRound = h.battle.round + 1
			end,
			stunned = function()
				enemy.interruptRound = h.battle.round
			end,
			weakened = function()
				enemy.weakness = 20
			end,
		}
		for name, apply in afflictions do
			apply()
			local hit = surge()
			T.truthy(hit >= 195 and hit <= 225, `{name}: {hit}`)
			table.clear(enemy.burns)
			enemy.frozenRound, enemy.interruptRound, enemy.weakness = nil, nil, 0
		end
		enemy.frozenRound = h.battle.round - 1
		local thawed = surge()
		T.truthy(thawed <= 150, "a freeze that is over doesn't count")
		-- A mark counts too, and still goes off on the same hit.
		enemy.mark = 40
		local marked = surge()
		T.truthy(marked >= 247 and marked <= 285, `marked {marked}`)
		T.equal(enemy.mark, 0)

		local h2 = start(1, {
			{ id = "E1", displayName = "Thornling 1", kind = "thornling" },
			{ id = "E2", displayName = "Thornling 2", kind = "thornling" },
		})
		local caster = get(h2, "P1")
		caster.energy = 2
		caster.hand[1] = { cardId = "cm", spellId = "tempest_conductive_mark" }
		local events = h2.battle.rules.resolveCast(h2.battle, caster, {
			kind = "Cast",
			battleId = "b1",
			round = h2.battle.round,
			cardId = "cm",
			targetId = "E1",
		})
		for _, id in { "E1", "E2" } do
			local applied = find(events, "StatusApplied", id)
			T.truthy(applied and applied.status == "Mark" and applied.amount == 40, `{id} marked`)
			T.equal(get(h2, id).mark, 40)
		end
		T.equal(caster.energy, 0, "paid")
	end)

	T.test("P5: Vitality comes from healing that lands, caps at 3, and is spent by an empowered spell", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		local n = 0
		local function cast(caster: any, spellId: string, targetId: string): { any }
			n += 1
			caster.energy = 4
			caster.hand[1] = { cardId = `v{n}`, spellId = spellId }
			return h.battle.rules.resolveCast(h.battle, caster, {
				kind = "Cast",
				battleId = "b1",
				round = h.battle.round,
				cardId = `v{n}`,
				targetId = targetId,
			})
		end
		-- A heal on full health gives nothing.
		T.equal(find(cast(p1, "verdant_bloom", "P2"), "StatusApplied", "P1"), nil, "overhealing gives no charge")
		T.equal(p1.vitality, 0)
		-- 140 healed: two charges (60 each, rounded down).
		p2.health = 100
		local gained = find(cast(p1, "verdant_bloom", "P2"), "StatusApplied", "P1")
		T.truthy(gained and gained.status == "Vitality" and gained.amount == 2, "two charges")
		T.equal(p1.vitality, 2)
		-- Sanctuary healing both (empowered by the 2 charges, then 3 more): capped at 3.
		p1.health, p2.health = 100, 100
		cast(p1, "verdant_sanctuary", "P1")
		T.equal(p1.vitality, BattleRules.Vitality.Max, "capped")
		-- An empowered hit spends them all: +40% each (P16: Nature's Touch, was +20%).
		local events = cast(p1, "verdant_natures_touch", "E1")
		local spent = find(events, "StatusTick", "P1")
		T.truthy(spent and spent.status == "Vitality" and spent.amount == 3, "all spent")
		local hit = find(events, "Damage", "E1").amount
		T.truthy(hit >= 352 and hit <= 396, `empowered hit {hit}`) -- 160-180, +120%
		T.equal(p1.vitality, 0)
		-- Another school's heal gives none.
		p2.health = 100
		cast(p1, "ember_hearthfire", "P2")
		T.equal(p1.vitality, 0, "only Verdant healing")
	end)

	T.test("P5: Life Bond sends half of an enemy's hit on the ally to the caster, not on itself", function()
		local h = start(2)
		local p1, p2, enemy = get(h, "P1"), get(h, "P2"), get(h, "E1")
		local function bond(targetId: string): { any }
			p2.energy = 2
			p2.hand[1] = { cardId = `bond-{targetId}`, spellId = "verdant_life_bond" }
			return h.battle.rules.resolveCast(h.battle, p2, {
				kind = "Cast",
				battleId = "b1",
				round = h.battle.round,
				cardId = `bond-{targetId}`,
				targetId = targetId,
			})
		end
		local function enemyHits(targetId: string): { any }
			enemy.energy = 1
			enemy.hand = { { cardId = `e-{h.battle.round}-{targetId}`, spellId = "enemy_cinder_bolt" } }
			return h.battle.rules.resolveCast(h.battle, enemy, {
				kind = "Cast",
				battleId = "b1",
				round = h.battle.round,
				cardId = `e-{h.battle.round}-{targetId}`,
				targetId = targetId,
			})
		end
		local applied: any = find(bond("P2"), "StatusApplied", "P2")
		T.equal(applied, nil, "on itself: only the shield")
		T.equal(p2.bond, nil)
		applied = nil
		for _, event in bond("P1") do
			if event.kind == "StatusApplied" and event.status == "Bond" then
				applied = event
			end
		end
		T.truthy(applied and applied.targetId == "P1" and applied.amount == 50 and applied.turns == 3, "bonded")
		p1.shield, p2.shield = 0, 0
		local events = enemyHits("P1")
		local own = find(events, "Damage", "P1")
		local tick = find(events, "StatusTick", "P1")
		local shared = find(events, "Damage", "P2")
		T.truthy(tick and tick.status == "Bond" and shared and shared.amount == tick.amount, "shared")
		T.equal(shared.amount, math.floor((own.amount + shared.amount) / 2), "half, rounded down")
		T.equal(p1.health + p2.health, 2 * p1.maxHealth - own.amount - shared.amount)
		-- Through the bond's last round, then gone.
		h.battle.round += 2
		T.truthy(find(enemyHits("P1"), "Damage", "P2"), "still holds in its last round")
		h.battle.round += 1
		T.equal(find(enemyHits("P1"), "Damage", "P2"), nil, "over")
		-- A fallen caster shares nothing.
		bond("P1")
		p2.health = 0
		T.equal(find(enemyHits("P1"), "Damage", "P2"), nil, "caster down")
	end)

	-- P7: cooperative reactions (ReactionConfig).
	local function castAs(h: Harness, caster: Participant, spellId: string, targetId: string): { any }
		caster.energy = 4
		local cardId = `p7-{caster.id}-{spellId}-{targetId}-{h.battle.round}-{#caster.discard}`
		caster.hand[1] = { cardId = cardId, spellId = spellId }
		return h.battle.rules.resolveCast(h.battle, caster, {
			kind = "Cast",
			battleId = "b1",
			round = h.battle.round,
			cardId = cardId,
			targetId = targetId,
		})
	end
	local function reactionDamage(events: { any }, reaction: string): any
		for _, event in events do
			if event.kind == "Damage" and event.reaction == reaction then
				return event
			end
		end
		return nil
	end

	T.test(
		"P7: Overcharge: a Tempest hit on a burning target takes a turn off each burn and lands 150% of it",
		function()
			local h = start(2)
			quietEnemy(h)
			local p1, e = get(h, "P1"), get(h, "E1")
			e.burns = {
				{ damagePerTurn = 70, turnsLeft = 2, casterId = "P2" },
				{ damagePerTurn = 30, turnsLeft = 1, casterId = "P2" },
			}
			local before = e.health
			local events = castAs(h, p1, "tempest_static_strike", "E1")
			local reaction = find(events, "Reaction", "E1")
			T.truthy(reaction and reaction.reaction == "Overcharge" and reaction.sourceId == "P1", "reported")
			local burst = reactionDamage(events, "Overcharge")
			T.truthy(burst and burst.spellId == nil, "its own damage event")
			T.equal(burst.amount, math.floor((70 + 30) * 1.5), "150% of one tick of each burn")
			T.equal(#e.burns, 1, "the 1-turn burn is used up")
			T.equal(e.burns[1].turnsLeft, 1, "the other loses a turn")
			T.equal(before - e.health, BattleRules.schoolDamage(BattleRules.Enemy, "Tempest", 75) + burst.amount)
			-- Only Tempest hits; nothing burning, nothing happens.
			T.equal(find(castAs(h, p1, "tempest_storm_charge", "P1"), "Reaction"), nil, "no damage, no reaction")
			e.burns = {}
			T.equal(find(castAs(h, p1, "tempest_static_strike", "E1"), "Reaction"), nil)
			-- The caster's own burns don't count: it takes two players.
			e.burns = { { damagePerTurn = 30, turnsLeft = 3, casterId = "P1" } }
			T.equal(find(castAs(h, p1, "tempest_static_strike", "E1"), "Reaction"), nil, "own burn")
			T.equal(e.burns[1].turnsLeft, 3, "left alone")
		end
	)

	T.test("P7: Stormguard: a Tempest player behind a Glacier shield deals 20% more with that spell", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2, e = get(h, "P1"), get(h, "P2"), get(h, "E1")
		-- Without a shield: the plain hit.
		local before = e.health
		T.equal(find(castAs(h, p1, "tempest_static_strike", "E1"), "Reaction"), nil)
		local plain = before - e.health
		-- A Glacier ally's shield on the Tempest player.
		castAs(h, p2, "glacier_crystal_barrier", "P1")
		T.equal(p1.shieldSchool, "Glacier")
		before = e.health
		local events = castAs(h, p1, "tempest_static_strike", "E1")
		local reaction = find(events, "Reaction", "P1")
		T.truthy(reaction and reaction.reaction == "Stormguard", "reported on the caster")
		T.equal(before - e.health, BattleRules.schoolDamage(BattleRules.Enemy, "Tempest", math.floor(75 * 1.2)))
		T.truthy(before - e.health > plain, "harder than plain")
		T.equal(p1.shield, 120, "the shield isn't spent")
		-- A Verdant shield doesn't count, and a broken shield forgets its school.
		castAs(h, p2, "verdant_life_bond", "P1")
		T.equal(p1.shieldSchool, "Verdant", "the newest shield's school")
		T.equal(find(castAs(h, p1, "tempest_static_strike", "E1"), "Reaction"), nil)
		castAs(h, p2, "glacier_crystal_barrier", "P1")
		CombatRules.applyDamage(p1, 1000)
		T.equal(p1.shieldSchool, nil, "gone with the shield")
		-- Its own Glacier shield doesn't count: it takes two players.
		castAs(h, p1, "glacier_crystal_barrier", "P1")
		T.equal(find(castAs(h, p1, "tempest_static_strike", "E1"), "Reaction"), nil, "own shield")
	end)

	T.test("P7: Living Bastion: a Verdant heal on a Glacier-shielded ally adds 40% of the heal as shield", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		-- No shield: a plain heal.
		T.equal(find(castAs(h, p2, "verdant_bloom", "P1"), "Reaction"), nil)
		castAs(h, p1, "glacier_crystal_barrier", "P1")
		local events = castAs(h, p2, "verdant_bloom", "P1")
		local reaction = find(events, "Reaction", "P1")
		T.truthy(reaction and reaction.reaction == "LivingBastion" and reaction.sourceId == "P2", "reported")
		T.equal(find(events, "ShieldGained", "P1").amount, math.floor(140 * 0.4), "on full health too")
		T.equal(p1.shield, 120 + 56)
		-- Capped at the shield cap.
		p1.shield = BattleRules.ShieldCap - 10
		T.equal(find(castAs(h, p2, "verdant_bloom", "P1"), "ShieldGained", "P1").amount, 10)
		-- Every ally a Sanctuary heals.
		castAs(h, p1, "glacier_crystal_barrier", "P2")
		local count = 0
		for _, event in castAs(h, p2, "verdant_sanctuary", "P2") do
			if event.kind == "Reaction" then
				count += 1
			end
		end
		T.equal(count, 2, "both shielded allies")
		-- A Verdant player's heal on its own Glacier shield isn't a reaction.
		castAs(h, p2, "glacier_crystal_barrier", "P1")
		T.equal(find(castAs(h, p2, "verdant_bloom", "P1"), "Reaction"), nil, "own shield")
	end)

	T.test("P9: the enemy finishes off whoever a hit would bring down, and spreads its attacks after that", function()
		local h = start(2)
		local p1, p2, enemy = get(h, "P1"), get(h, "P2"), get(h, "E1")
		enemy.hand = {
			{ cardId = "a", spellId = "enemy_frost_lance" },
			{ cardId = "b", spellId = "enemy_frost_lance" },
		}
		p1.health, p2.health = 600, 150 -- a lance (170 on average) finishes P2
		for _ = 1, 20 do
			enemy.energy = 4
			local plan = EnemyAI.plan(h.battle, enemy, 2)
			T.equal((plan[1] :: any).targetId, "P2", "the kill first")
			T.equal((plan[2] :: any).targetId, "P1", "not twice at someone already finished")
		end
		-- A shield counts: 150 health + 100 shield is out of reach, so there's no sure kill to plan around.
		p2.shield = 100
		enemy.energy = 4
		local plan = EnemyAI.plan(h.battle, enemy, 2)
		T.equal((plan[1] :: any).targetId, "P2", "the weakest (this test's rolls always focus)")
		T.equal((plan[2] :: any).targetId, "P2", "still standing after one lance (80 left)")
	end)

	T.test("P9: the enemy avoids a reflecting player while it can hit someone else", function()
		local h = start(2)
		local p1, p2, enemy = get(h, "P1"), get(h, "P2"), get(h, "E1")
		enemy.hand = { { cardId = "a", spellId = "enemy_frost_lance" } }
		p1.reflect = 120
		p1.health = 300 -- the weakest, but reflecting
		for _ = 1, 20 do
			enemy.energy = 2
			T.equal((EnemyAI.plan(h.battle, enemy, 1)[1] :: any).targetId, "P2")
		end
		-- Only the reflecting player left: it attacks anyway.
		p2.connected = false
		enemy.energy = 2
		T.equal((EnemyAI.plan(h.battle, enemy, 1)[1] :: any).targetId, "P1")
	end)

	T.test(
		"P9: enemies burn and hex players; a cleanse removes burns, weakness and a coming freeze, nothing else",
		function()
			local h = start(2)
			local p1, p2, enemy = get(h, "P1"), get(h, "P2"), get(h, "E1")
			local function enemyCasts(spellId: string, targetId: string): { any }
				enemy.energy = 2
				local cardId = `e-{spellId}-{#enemy.discard}`
				enemy.hand = { { cardId = cardId, spellId = spellId } }
				return h.battle.rules.resolveCast(
					h.battle,
					enemy,
					{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = cardId, targetId = targetId }
				)
			end
			enemyCasts("enemy_smoldering_thorns", "P1")
			T.equal(#p1.burns, 1, "thorns burn")
			T.equal(p1.burns[1].damagePerTurn, 25)
			enemyCasts("enemy_hollow_curse", "P1")
			T.equal(p1.weakness, 20, "curse weakens")
			p1.charm, p1.shield = 20, 50
			p1.frozenRound = h.battle.round + 1
			p2.energy = 2
			p2.hand[1] = { cardId = "grace", spellId = "glacier_winters_grace" }
			local events = h.battle.rules.resolveCast(
				h.battle,
				p2,
				{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "grace", targetId = "P1" }
			)
			local cleansed = find(events, "Cleansed", "P1")
			T.truthy(cleansed, "reported")
			T.equal(cleansed.burns, 1)
			T.equal(cleansed.weakness, 20)
			T.equal(cleansed.freeze, true)
			T.equal(#p1.burns, 0)
			T.equal(p1.weakness, 0)
			T.equal(p1.frozenRound, nil)
			T.equal(p1.charm, 20, "a boost stays")
			T.equal(p1.shield, 150, "the shield stays and Winter's Grace adds 100")
			-- Nothing to remove: still cast, shown as nothing.
			p2.energy = 2
			p2.hand[1] = { cardId = "grace2", spellId = "glacier_winters_grace" }
			local again = h.battle.rules.resolveCast(
				h.battle,
				p2,
				{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "grace2", targetId = "P1" }
			)
			local none = find(again, "Cleansed", "P1")
			T.truthy(none and none.burns == 0 and none.weakness == 0 and none.freeze == false, "nothing to cleanse")
		end
	)

	T.test("P9: Purifying Flame cleanses and boosts every ally", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		p1.burns = { { damagePerTurn = 25, turnsLeft = 2, casterId = "E1" } }
		p2.weakness = 30
		p1.energy = 2
		p1.hand[1] = { cardId = "flame", spellId = "ember_purifying_flame" }
		h.battle.rules.resolveCast(
			h.battle,
			p1,
			{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "flame", targetId = "P1" }
		)
		T.equal(#p1.burns, 0)
		T.equal(p2.weakness, 0)
		T.equal(p1.charm, 20)
		T.equal(p2.charm, 20)
	end)

	-- P9: telegraphs, charged attacks and the (switched-off) initiative order.
	local function slamReady(h: Harness): Participant
		local e = get(h, "E1")
		e.hand = { { cardId = "slam", spellId = "enemy_hollow_slam" } }
		e.energy = 3
		e.actions = h.battle.rules.chooseEnemyActions(h.battle, e)
		return e
	end
	local function enemyRow(h: Harness): any
		for _, row in Battle.snapshot(h.battle).participants do
			if row.id == "E1" then
				return row
			end
		end
		return nil
	end
	local function pass(h: Harness, id: string)
		h.now += 1
		Battle.submit(h.battle, id, { kind = "Pass", battleId = "b1", round = h.battle.round })
	end

	T.test("P9: enemies plan when planning starts, the snapshot shows it, and that is what they cast", function()
		local h = start(1)
		local row = enemyRow(h)
		T.truthy(row.intents and #row.intents == 1, "one telegraphed action (solo)")
		local intent = row.intents[1]
		T.truthy(SpellConfig.ById[intent.spellId] and intent.targetId == "P1", "a spell at the player")
		pass(h, "P1")
		local cast = find(resolveEvents(h), "SpellCast")
		T.truthy(cast and cast.casterId == "E1" and cast.spellId == intent.spellId, "the telegraphed spell")
		T.equal(Battle.snapshot(h.battle).participants[1].intents, nil, "players have no telegraph")
	end)

	T.test("P9: a charged attack is paid and telegraphed, then lands a round later", function()
		local h = start(1)
		local p1 = get(h, "P1")
		local e = slamReady(h)
		T.equal(enemyRow(h).intents[1].spellId, "enemy_hollow_slam", "telegraphed")
		pass(h, "P1")
		local started = find(resolveEvents(h), "ChargeStarted")
		T.truthy(started and started.landsRound == 2 and started.targetId == "P1", "winding up")
		T.equal(find(resolveEvents(h), "Damage", "P1"), nil, "nothing lands yet")
		T.equal(e.energy, 0 + BattleRules.Energy.PerRound, "paid (plus this round's gain)")
		local row = enemyRow(h)
		T.truthy(row.charging and row.charging.landsRound == 2, "the HUD sees the charge")
		T.truthy(row.intents[1].charged and row.intents[1].spellId == "enemy_hollow_slam", "it goes off this round")
		local before = p1.health
		pass(h, "P1")
		local hit = find(resolveEvents(h), "Damage", "P1")
		T.truthy(hit and hit.spellId == "enemy_hollow_slam", "it lands")
		T.equal(before - p1.health, 300, "this test's rolls are the lowest")
		T.equal(e.charging, nil, "spent")
	end)

	T.test("P9: an interrupt in the landing round, or a freeze before it, breaks the charge", function()
		local h = start(1)
		local p1 = get(h, "P1")
		slamReady(h)
		pass(h, "P1")
		p1.energy = 5
		T.equal(castSpell(h, "P1", "tempest_thunderclap", "E1"), nil)
		local broken = find(resolveEvents(h), "ChargeBroken")
		T.truthy(broken and broken.reason == "Interrupt" and broken.spellId == "enemy_hollow_slam", "interrupted")
		T.equal(p1.health, p1.maxHealth, "never landed")

		local g = start(1)
		local q1 = get(g, "P1")
		slamReady(g)
		q1.energy = 5
		T.equal(castSpell(g, "P1", "glacier_rime_shackle", "E1"), nil) -- players act first: frozen for round 2
		T.truthy(find(resolveEvents(g), "ChargeStarted"), "the charge still starts")
		pass(g, "P1")
		local frozen = find(resolveEvents(g), "ChargeBroken")
		T.truthy(frozen and frozen.reason == "Freeze", "frozen")
		T.equal(q1.health, q1.maxHealth, "never landed")
	end)

	T.test(
		"P9: initiative is off: players first; switched on, quick spells go first and ties keep that order",
		function()
			local Initiative = require("@game/ServerScriptService/Server/Gameplay/Initiative")
			T.equal(BattleRules.Initiative.Enabled, false, "not live yet")
			local h = start(2)
			local p1, p2, e = get(h, "P1"), get(h, "P2"), get(h, "E1")
			p1.actions = {
				{
					kind = "Cast",
					battleId = "b1",
					round = 1,
					cardId = give(h, "P1", "ember_inferno_wyrm"),
					targetId = "E1",
				},
			}
			p2.actions = {
				{
					kind = "Cast",
					battleId = "b1",
					round = 1,
					cardId = give(h, "P2", "glacier_crystal_barrier"),
					targetId = "P2",
				},
			}
			e.hand = { { cardId = "bolt", spellId = "enemy_cinder_bolt" } }
			e.actions = { { kind = "Cast", battleId = "b1", round = 1, cardId = "bolt", targetId = "P1" } }
			local function ids(entries: { any }): string
				local list = {}
				for _, entry in entries do
					table.insert(list, entry.actor.id)
				end
				return table.concat(list, ",")
			end
			T.equal(ids(Initiative.order(h.battle)), "P1,P2,E1", "off: the order it always had")
			T.equal(
				ids(Initiative.order(h.battle, true)),
				"P2,P1,E1",
				"on: the quick shield first; the slow wyrm (with the player bonus) ties the bolt, and ties go to players"
			)
			T.equal(Initiative.spellPriority(SpellConfig.ById.tempest_thunderclap), 1, "interrupts are quick")
			T.equal(Initiative.spellPriority(SpellConfig.ById.enemy_hollow_slam), -1, "charged attacks are slow")
			T.equal(Initiative.spellPriority(SpellConfig.ById.ember_cinder_bolt), 0)
		end
	)

	T.test(
		"P9: the Sentinel boss calls Bramble Sprouts below 67%, winds up slams below 34%, and its summons fall with it",
		function()
			local h = start(1, { { id = "E1", displayName = "Hollow Sentinel", kind = "hollow_sentinel_boss" } })
			local boss = get(h, "E1")
			T.equal(boss.maxHealth, 900)
			-- A big hit takes it under 67%: the next round opens phase 1 and a Thornling joins.
			boss.health = 500
			pass(h, "P1")
			local opening = h.batches[#h.batches].events
			local phase = find(opening, "BossPhase")
			T.truthy(phase and phase.phase == 1 and phase.name == "The Thicket Wakes", "phase 1")
			local summoned = find(opening, "Summoned")
			T.truthy(summoned and summoned.sourceId == "E1" and summoned.participantId == "E2", "a Bramble Sprout")
			local thornling = get(h, "E2")
			T.equal(thornling.enemyKind, "bramble_sprout")
			T.equal(thornling.summonerId, "E1")
			T.truthy(thornling.health > 0 and #thornling.hand > 0, "set up and holding cards")
			T.truthy(#thornling.actions > 0, "it plans this round")
			T.equal(#Battle.snapshot(h.battle).participants, 3, "in the snapshot")
			-- Under 34%: phase 2 puts a Hollow Slam in its hand.
			boss.health = 250
			pass(h, "P1")
			T.equal(boss.bossPhase, 2)
			local hasSlam = false
			for _, card in boss.hand do
				hasSlam = hasSlam or card.spellId == "enemy_hollow_slam"
			end
			T.truthy(hasSlam or boss.charging ~= nil, "a slam to wind up")
			-- When it falls, its Thornling falls with it and the fight is won.
			boss.health = 1
			local p1 = get(h, "P1")
			p1.energy = 5
			T.equal(castSpell(h, "P1", "ember_cinder_bolt", "E1"), nil)
			T.equal(h.battle.outcome, "Victory")
			T.equal(get(h, "E2").health, 0, "the summon fell with it")
			-- A rematch starts without the summon, from the opening phase.
			for _, p in h.battle.order do
				if p.kind == "Player" then
					h.now += 1
					Battle.submit(h.battle, p.id, { kind = "Rematch", battleId = "b1" })
				end
			end
			T.equal(Battle.participant(h.battle, "E2"), nil, "summon gone")
			T.equal(get(h, "E1").bossPhase, nil)
		end
	)

	T.test("P9: the Colossus guards on even rounds, lets its storm loose when full, then is Vulnerable", function()
		local h = start(1, { { id = "E1", displayName = "Stormbound Colossus", kind = "stormbound_colossus" } })
		local c, p1 = get(h, "E1"), get(h, "P1")
		T.equal(c.storm, 1, "round 1 (Offense): +1")
		T.equal(CombatRules.stanceTaken(h.battle, c), 0)
		pass(h, "P1")
		-- Round 2: Guard. Takes 30% less (P10b), plans only shields, storm +2.
		T.equal(h.battle.round, 2)
		T.equal(c.storm, 3)
		T.equal(CombatRules.stanceTaken(h.battle, c), -30)
		for _, action in c.actions do
			if action.kind == "Cast" then
				local spellId
				for _, card in c.hand do
					if card.cardId == (action :: any).cardId then
						spellId = card.spellId
					end
				end
				T.equal(SpellConfig.ById[spellId].targeting, "SingleAlly", "guarding: shields only")
			end
		end
		local guarded = false
		for _, status in enemyRow(h).statuses do
			guarded = guarded or (status.kind == "Guarded" and status.amount == 30)
		end
		T.truthy(guarded, "the HUD sees the guard")
		-- Fill the storm: next round it empties into Stormbreak, winds up, and lands the round after on everyone.
		c.storm = 5
		pass(h, "P1")
		T.truthy(find(h.batches[#h.batches].events, "StatusTick", "E1"), "the storm breaks loose")
		T.equal(enemyRow(h).intents[1].spellId, "enemy_stormbreak", "telegraphed")
		pass(h, "P1")
		T.truthy(c.charging, "winding up")
		local before = p1.health
		pass(h, "P1")
		local events = resolveEvents(h)
		local hit = find(events, "Damage", "P1")
		T.truthy(hit and hit.spellId == "enemy_stormbreak", "Stormbreak lands")
		T.truthy(p1.health < before)
		local vulnerable = find(events, "StatusApplied", "E1")
		T.truthy(vulnerable and vulnerable.status == "Vulnerable" and vulnerable.amount == 50, "now Vulnerable")
		-- The next round: +50% damage taken and it does nothing.
		T.equal(CombatRules.stanceTaken(h.battle, c), 50)
		T.equal(#c.actions, 1)
		T.equal(c.actions[1].kind, "Pass", "can't act")
	end)

	T.test("P9: breaking Stormbreak with an interrupt still leaves the Colossus Vulnerable", function()
		local h = start(1, { { id = "E1", displayName = "Stormbound Colossus", kind = "stormbound_colossus" } })
		local c, p1 = get(h, "E1"), get(h, "P1")
		c.storm = 5
		pass(h, "P1") -- round 2 starts: storm full, Stormbreak planned
		pass(h, "P1") -- it winds up
		p1.energy = 5
		T.equal(castSpell(h, "P1", "tempest_thunderclap", "E1"), nil)
		local events = resolveEvents(h)
		T.truthy(find(events, "ChargeBroken"), "broken")
		T.equal(find(events, "Damage", "P1"), nil, "nothing landed")
		T.equal(c.vulnerableRound, h.battle.round, "Vulnerable this round")
	end)

	T.test("G42: initiative behind a flag; Haste and Delay move actors; telegraphs and the projected order", function()
		local Initiative = require("@game/ServerScriptService/Server/Gameplay/Initiative")
		T.equal(BattleRules.Initiative.Enabled, false, "legacy order live until approved")
		local h = start(1)
		local p1, e = get(h, "P1"), get(h, "E1")
		p1.actions = {
			{ kind = "Cast", battleId = "b1", round = 1, cardId = give(h, "P1", "ember_cinder_bolt"), targetId = "E1" },
		}
		e.hand = { { cardId = "bolt", spellId = "enemy_cinder_bolt" } }
		e.actions = { { kind = "Cast", battleId = "b1", round = 1, cardId = "bolt", targetId = "P1" } }
		local function ids(): string
			local list = {}
			for _, entry in Initiative.order(h.battle) do
				table.insert(list, entry.actor.id)
			end
			return table.concat(list, ",")
		end
		local function intentSpeed(): number?
			for _, p in Battle.snapshot(h.battle).participants do
				if p.id == "E1" then
					return (p.intents :: any)[1].speed
				end
			end
			return nil
		end
		T.equal(intentSpeed(), nil, "no speed shown while the battle isn't ordered by initiative")
		T.equal(Battle.snapshot(h.battle).turnOrder, nil, "nor an order")
		h.battle.initiative = true
		T.equal(ids(), "P1,E1", "the player bonus keeps players first")
		T.equal(intentSpeed(), 0)
		local snap = Battle.snapshot(h.battle)
		T.truthy(snap.initiative, "the snapshot says the battle is ordered by initiative")
		local order = snap.turnOrder :: any
		T.equal(#order, 2)
		T.equal(order[1].participantId, "P1")
		T.equal(order[1].speed, 1, "an ordinary spell plus the player bonus")
		e.haste = { amount = 1, fromRound = 1, untilRound = 2 }
		T.equal(ids(), "P1,E1", "Haste 1 only ties the bonus: still players first")
		e.haste = { amount = 2, fromRound = 1, untilRound = 2 }
		T.equal(ids(), "E1,P1", "Haste 2: the enemy goes first")
		T.equal(intentSpeed(), 2, "and its telegraph says so")
		local hasted
		for _, p in Battle.snapshot(h.battle).participants do
			for _, status in p.statuses do
				hasted = hasted or (status.kind == "Hasted" and status)
			end
		end
		T.truthy(hasted and hasted.amount == 2 and hasted.turnsLeft == 2, "Hasted shows on its row")
		e.haste = { amount = 2, fromRound = 2, untilRound = 2 }
		T.equal(ids(), "P1,E1", "not before it starts")
		e.haste = nil
		p1.delay = { amount = 2, fromRound = 1, untilRound = 3 }
		T.equal(ids(), "E1,P1", "Delay: the player falls behind")
		h.battle.initiative = false
		T.equal(ids(), "P1,E1", "switched off again: player-first, whatever the statuses")
	end)

	T.test("G42: Cleanse lifts a Delay", function()
		local h = start(1)
		local p1 = get(h, "P1")
		quietEnemy(h)
		p1.delay = { amount = 1, fromRound = 1, untilRound = 3 }
		p1.energy = 5
		T.equal(castSpell(h, "P1", "verdant_purify", "P1"), nil)
		local cleansed = find(resolveEvents(h), "Cleansed", "P1")
		T.truthy(cleansed and cleansed.delay == 1, "the event says a delay went")
		T.equal(p1.delay, nil)
	end)

	T.test("G42: an initiative battle logs its turn order at resolve; the legacy order logs none", function()
		local h = start(1)
		quietEnemy(h)
		local p1 = get(h, "P1")
		p1.energy = 5
		T.equal(castSpell(h, "P1", "glacier_crystal_barrier", "P1"), nil)
		T.equal(find(resolveEvents(h), "TurnOrder"), nil, "legacy: no turn order event")
		h.battle.initiative = true
		quietEnemy(h)
		p1.energy = 5
		T.equal(castSpell(h, "P1", "glacier_crystal_barrier", "P1"), nil)
		local events = resolveEvents(h)
		local order = find(events, "TurnOrder")
		T.truthy(order, "logged")
		T.equal(events[2].kind, "TurnOrder", "right after the phase change")
		T.equal(order.slots[1].participantId, "P1")
		T.equal(order.slots[1].speed, 2, "quick shield + player bonus")
	end)

	T.test("G42: an enemy kind's own spell priority beats the spell's default", function()
		local Initiative = require("@game/ServerScriptService/Server/Gameplay/Initiative")
		local h = start(1, { { id = "E1", displayName = "Thornling", kind = "thornling" } })
		local thornling = get(h, "E1")
		local strike = SpellConfig.ById.enemy_static_strike
		T.equal(Initiative.spellPriority(strike), 0, "an ordinary strike by default")
		T.equal(Initiative.castingPriority(thornling, strike), 1, "a thornling's is quick")
		T.equal(Initiative.castingPriority(get(h, "P1"), strike), 0, "kinds only change their own")
		h.battle.initiative = true
		local p1 = get(h, "P1")
		p1.actions = {
			{
				kind = "Cast",
				battleId = "b1",
				round = 1,
				cardId = give(h, "P1", "ember_inferno_wyrm"),
				targetId = "E1",
			},
		}
		thornling.hand = { { cardId = "s", spellId = "enemy_static_strike" } }
		thornling.actions = { { kind = "Cast", battleId = "b1", round = 1, cardId = "s", targetId = "P1" } }
		T.equal(Initiative.order(h.battle)[1].actor.id, "E1", "the quick strike beats a slow summon")
	end)

	T.test(
		"G42: four players against three enemies: every action once, by speed, ties in seat order, as projected",
		function()
			local h = start(4, {
				{ id = "E1", displayName = "Thornling", kind = "thornling" },
				{ id = "E2", displayName = "Thornling", kind = "thornling" },
				{ id = "E3", displayName = "Thornling", kind = "thornling" },
			})
			h.battle.initiative = true
			local function cast(id: string, spellId: string, targetId: string)
				local p = get(h, id)
				p.energy = 10
				p.actions = {
					{ kind = "Cast", battleId = "b1", round = 1, cardId = give(h, id, spellId), targetId = targetId },
				}
			end
			cast("P1", "ember_inferno_wyrm", "E1") -- slow (-1) + player bonus: 0
			cast("P2", "glacier_crystal_barrier", "P2") -- quick (+1) + bonus: 2
			cast("P3", "ember_cinder_bolt", "E1") -- ordinary + bonus: 1
			local spells = { E1 = "enemy_static_strike", E2 = "enemy_cinder_bolt", E3 = "enemy_cinder_bolt" }
			for _, id in { "E1", "E2", "E3" } do
				local e = get(h, id)
				e.hand = { { cardId = `c{id}`, spellId = spells[id] } }
				e.actions = { { kind = "Cast", battleId = "b1", round = 1, cardId = `c{id}`, targetId = "P4" } }
			end
			local function ids(slots: { any }): string
				local list = {}
				for _, slot in slots do
					table.insert(list, slot.participantId)
				end
				return table.concat(list, ",")
			end
			-- A thornling's Static Strike is quick for it (1): it ties the players' ordinary spells and players win ties.
			T.equal(ids(Battle.snapshot(h.battle).turnOrder :: any), "P2,P3,E1,P1,E2,E3", "projected before P4 chooses")
			get(h, "P4").energy = 10
			T.equal(castSpell(h, "P4", "ember_cinder_bolt", "E1"), nil)
			local events = resolveEvents(h)
			local order = find(events, "TurnOrder")
			T.equal(ids(order.slots), "P2,P3,P4,E1,P1,E2,E3", "resolved: P4 slots in by seat among the 1s")
			local casters, seen = {}, {}
			for _, event in events do
				if event.kind == "SpellCast" then
					T.truthy(not seen[event.casterId], `{event.casterId} acts once`)
					seen[event.casterId] = true
					table.insert(casters, event.casterId)
				end
			end
			T.equal(table.concat(casters, ","), "P2,P3,P4,E1,P1,E2,E3", "and the spells go off in that order")
		end
	)

	T.test("G42: an interrupt still beats a Hasted enemy's charged release; Momentum adds its speed", function()
		local Initiative = require("@game/ServerScriptService/Server/Gameplay/Initiative")
		local h = start(1)
		h.battle.initiative = true
		local p1, e = get(h, "P1"), get(h, "E1")
		e.hand = { { cardId = "slam", spellId = "enemy_hollow_slam" } }
		e.energy = 3
		e.actions = h.battle.rules.chooseEnemyActions(h.battle, e)
		h.now += 1
		Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b1", round = 1 })
		T.truthy(find(resolveEvents(h), "ChargeStarted"), "winding up")
		e.haste = { amount = 2, fromRound = 2, untilRound = 2 }
		for _, row in Battle.snapshot(h.battle).participants do
			if row.id == "E1" then
				T.equal((row.intents :: any)[1].speed, 1, "the release: slow (-1) + Haste 2, shown on its telegraph")
			end
		end
		p1.energy = 5
		T.equal(castSpell(h, "P1", "tempest_thunderclap", "E1"), nil)
		local events = resolveEvents(h)
		T.equal(find(events, "TurnOrder").slots[1].participantId, "P1", "the interrupt (2) goes first")
		local broken = find(events, "ChargeBroken")
		T.truthy(broken and broken.reason == "Interrupt", "and breaks the charge")
		T.equal(p1.health, p1.maxHealth, "it never lands")

		local g = start(1)
		g.battle.initiative = true
		local z = get(g, "P1")
		local action = { kind = "Cast", battleId = "b1", round = 1, cardId = give(g, "P1", "ember_cinder_bolt") }
		z.momentum = BattleRules.Momentum.PriorityAt - 1
		T.equal(Initiative.score(g.battle, z, action :: any), 1, "below the mark: ordinary + bonus")
		z.momentum = BattleRules.Momentum.PriorityAt
		T.equal(Initiative.score(g.battle, z, action :: any), 1 + BattleRules.Momentum.Priority, "at it: faster")
		g.battle.initiative = false
		T.equal(Initiative.actionSpeed(g.battle, z, action :: any), nil, "and no speed at all with initiative off")
	end)

	-- P6: has the enemy cast `spellId` at `targetId` this round (planned, paid for).
	local function enemyCasts(h: Harness, enemyId: string, spellId: string, targetId: string)
		local e = get(h, enemyId)
		e.energy = 10
		e.hand = { { cardId = `ec-{spellId}`, spellId = spellId } }
		e.actions = {
			{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = `ec-{spellId}`, targetId = targetId },
		}
	end

	T.test("P6: Wind Veil makes the next single-target enemy spell miss; it builds Momentum", function()
		local h = start(1)
		local p1 = get(h, "P1")
		p1.energy = 5
		enemyCasts(h, "E1", "enemy_frost_lance", "P1")
		T.equal(castSpell(h, "P1", "zephyr_wind_veil", "P1"), nil)
		local events = resolveEvents(h)
		T.truthy(find(events, "StatusTick", "P1") and find(events, "StatusTick", "P1").status == "Evade", "missed")
		T.equal(find(events, "Damage", "P1"), nil, "no damage")
		T.equal(p1.health, p1.maxHealth)
		T.equal(p1.evadeRound, nil, "used up")
		T.equal(p1.momentum, 1, "Momentum +1")
		local applied = find(events, "StatusApplied", "P1")
		T.truthy(applied and applied.status == "Evade" and applied.turns == 1, "this round")
		-- It rests: a veil next round is shrugged off, so one card can't cancel every enemy turn.
		T.equal(p1.wardRestRound, h.battle.round, "resting through the next round")
		p1.energy = 5
		enemyCasts(h, "E1", "enemy_frost_lance", "P1")
		T.equal(castSpell(h, "P1", "zephyr_wind_veil", "P1"), nil)
		local again = resolveEvents(h)
		local shrug = find(again, "StatusApplied", "P1")
		T.truthy(shrug and shrug.status == "Evade" and shrug.turns == 0, "shrugged off")
		T.truthy(find(again, "Damage", "P1"), "the lance lands")
	end)

	T.test("P6: Wind Veil and Deflection don't stop charged attacks or spells at everyone", function()
		local h = start(1)
		local p1 = get(h, "P1")
		p1.evadeRound = 5
		enemyCasts(h, "E1", "enemy_hollow_slam", "P1")
		pass(h, "P1")
		T.truthy(get(h, "E1").charging, "winding up")
		pass(h, "P1")
		T.truthy(find(resolveEvents(h), "Damage", "P1"), "the slam lands through the veil")
		T.truthy(p1.evadeRound ~= nil, "the veil is still there")
	end)

	T.test("P6: Deflection throws the hit onto another enemy (or back at a lone attacker)", function()
		local h = start(1, {
			{ id = "E1", displayName = "Thornling 1", kind = "thornling" },
			{ id = "E2", displayName = "Thornling 2", kind = "thornling" },
		})
		local p1, e1, e2 = get(h, "P1"), get(h, "E1"), get(h, "E2")
		p1.deflectRound = h.battle.round
		enemyCasts(h, "E1", "enemy_cinder_bolt", "P1")
		e2.actions = {}
		e2.energy = 0
		local before = e2.health
		pass(h, "P1")
		local events = resolveEvents(h)
		local tick = find(events, "StatusTick", "P1")
		T.truthy(tick and tick.status == "Deflect", "deflected")
		T.equal(find(events, "Damage", "P1"), nil)
		T.truthy(e2.health < before, "the other thornling takes it")
		T.equal(p1.deflectRound, nil)
		-- Alone, the attacker hits itself.
		local solo = start(1)
		local q1, se = get(solo, "P1"), get(solo, "E1")
		q1.deflectRound = solo.battle.round
		enemyCasts(solo, "E1", "enemy_frost_lance", "P1")
		local full = se.health
		pass(solo, "P1")
		T.truthy(se.health < full, "the Sentinel's own lance hits it")
		T.equal(q1.health, q1.maxHealth)
	end)

	T.test("P6: Momentum caps at 3, Sky Sovereign spends it all for 20% more each", function()
		local h = start(1)
		quietEnemy(h)
		local p1 = get(h, "P1")
		p1.momentum = 3
		p1.energy = 10
		T.equal(castSpell(h, "P1", "zephyr_wind_blade", "E1"), nil)
		T.equal(p1.momentum, 3, "already full: no more")
		quietEnemy(h)
		p1.energy = 10
		T.equal(castSpell(h, "P1", "zephyr_sky_sovereign", "E1"), nil)
		local events = resolveEvents(h)
		local spent = find(events, "StatusTick", "P1")
		T.truthy(spent and spent.status == "Momentum" and spent.amount == 3, "all three spent")
		local hit = find(events, "Damage", "E1")
		T.truthy(hit and hit.amount + hit.absorbed >= math.floor(280 * 1.6), "+60%")
		T.equal(p1.momentum, 0)
	end)

	T.test(
		"P6: Tailwind boosts and hastens an ally; Headwind weakens and delays; Momentum quickens a Zephyr",
		function()
			local Initiative = require("@game/ServerScriptService/Server/Gameplay/Initiative")
			local h = start(2)
			quietEnemy(h)
			local p1, p2, e = get(h, "P1"), get(h, "P2"), get(h, "E1")
			p1.energy, p2.energy = 5, 5
			T.equal(castSpell(h, "P1", "zephyr_tailwind", "P2"), nil)
			T.equal(castSpell(h, "P2", "zephyr_headwind", "E1"), nil)
			T.equal(p2.charm, 20, "boosted")
			T.truthy(p2.haste and p2.haste.amount == 2, "hastened")
			T.equal(e.weakness, 20, "weakened")
			T.truthy(e.delay and e.delay.amount == 2, "delayed")
			-- Next round (initiative on): the ally gets +2, the enemy -2.
			T.equal(Initiative.statusModifier(h.battle, p2), 2)
			T.equal(Initiative.statusModifier(h.battle, e), -2)
			T.equal(p1.momentum, 1)
			p1.momentum = 2
			T.equal(Initiative.statusModifier(h.battle, p1), 1, "Momentum 2+: a step quicker")
		end
	)

	T.test("P6: enemies aim around a veiled player while someone else can be hit", function()
		local EnemyAI = require("@game/ServerScriptService/Server/Gameplay/EnemyAI")
		local h = start(2)
		local p1 = get(h, "P1")
		p1.evadeRound = h.battle.round + 1
		p1.health = 50 -- would be the lethal pick
		local e = get(h, "E1")
		e.energy = 10
		e.hand = { { cardId = "l", spellId = "enemy_frost_lance" } }
		for _, action in EnemyAI.plan(h.battle, e, 1) do
			if action.kind == "Cast" then
				T.equal((action :: any).targetId, "P2", "not the veiled one")
			end
		end
	end)

	-- P7b: the Zephyr reactions.
	T.test("P7b: Wildfire: a Zephyr hit fans an ally's burns 50%, once per burn; its own burns don't count", function()
		local h = start(2)
		quietEnemy(h)
		local p1, e = get(h, "P1"), get(h, "E1")
		e.burns = {
			{ damagePerTurn = 40, turnsLeft = 2, casterId = "P2" },
			{ damagePerTurn = 30, turnsLeft = 3, casterId = "P1" },
		}
		local events = castAs(h, p1, "zephyr_wind_blade", "E1")
		local reaction = find(events, "Reaction", "E1")
		T.truthy(reaction and reaction.reaction == "Wildfire" and reaction.sourceId == "P1", "reported")
		local applied = find(events, "StatusApplied", "E1")
		T.truthy(applied and applied.status == "Burn" and applied.amount == 60 and applied.turns == 2, "shown")
		T.equal(e.burns[1].damagePerTurn, 60, "the ally's burn fanned")
		T.equal(e.burns[2].damagePerTurn, 30, "its own burn left alone")
		-- Once per burn.
		T.equal(find(castAs(h, p1, "zephyr_wind_blade", "E1"), "Reaction"), nil, "already fanned")
		T.equal(e.burns[1].damagePerTurn, 60)
		-- Only Zephyr damage sets it off.
		e.burns = { { damagePerTurn = 40, turnsLeft = 2, casterId = "P2" } }
		T.equal(find(castAs(h, p1, "zephyr_wind_veil", "P1"), "Reaction"), nil, "no hit, no reaction")
		T.equal(find(castAs(h, p1, "ember_cinder_bolt", "E1"), "Reaction"), nil, "not Zephyr")
		T.equal(e.burns[1].damagePerTurn, 40)
	end)

	T.test("P7b: Thunderstorm: a Tempest hit on a foe an ally's Headwind slowed arcs 40% to every other foe", function()
		local h = start(2, {
			{ id = "E1", displayName = "Thornling 1", kind = "thornling" },
			{ id = "E2", displayName = "Thornling 2", kind = "thornling" },
			{ id = "E3", displayName = "Thornling 3", kind = "thornling" },
		})
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		-- Not slowed: a plain hit.
		T.equal(find(castAs(h, p1, "tempest_static_strike", "E1"), "Reaction"), nil)
		castAs(h, p2, "zephyr_headwind", "E1")
		T.equal(get(h, "E1").delay.casterId, "P2", "the Delay remembers its caster")
		local before2 = get(h, "E2").health
		local events = castAs(h, p1, "tempest_static_strike", "E1")
		local reaction = find(events, "Reaction", "E1")
		T.truthy(reaction and reaction.reaction == "Thunderstorm" and reaction.sourceId == "P1", "reported")
		local hit = find(events, "Damage", "E1")
		local arc = math.floor((hit.amount + hit.absorbed) * 0.4)
		T.truthy(arc > 0, "something to arc")
		for _, id in { "E2", "E3" } do
			local d = find(events, "Damage", id)
			T.truthy(d and d.reaction == "Thunderstorm" and d.amount == arc, `{id} struck`)
		end
		T.equal(before2 - get(h, "E2").health, arc)
		-- A Tempest player's own Headwind doesn't count.
		castAs(h, p1, "zephyr_headwind", "E2")
		T.equal(find(castAs(h, p1, "tempest_static_strike", "E2"), "Reaction"), nil, "own Headwind")
		-- It runs out with the Delay.
		get(h, "E1").delay.untilRound = h.battle.round - 1
		T.equal(find(castAs(h, p1, "tempest_static_strike", "E1"), "Reaction"), nil, "expired")
		-- Spells at everyone don't arc.
		castAs(h, p2, "zephyr_headwind", "E3")
		T.equal(find(castAs(h, p1, "tempest_thunder_drake", "E3"), "Reaction"), nil, "not single-target")
	end)

	T.test("P7b: Second Wind: a Verdant heal or Renewal on an ally holding Momentum heals 30% more", function()
		local h = start(2)
		quietEnemy(h)
		local p1, p2 = get(h, "P1"), get(h, "P2")
		p1.health = 100
		T.equal(find(castAs(h, p2, "verdant_bloom", "P1"), "Reaction"), nil, "no Momentum")
		T.equal(p1.health, 240)
		p1.health, p1.momentum = 100, 1
		local events = castAs(h, p2, "verdant_bloom", "P1")
		local reaction = find(events, "Reaction", "P1")
		T.truthy(reaction and reaction.reaction == "SecondWind" and reaction.sourceId == "P2", "reported")
		T.equal(p1.health, 100 + math.floor(140 * 1.3))
		T.equal(p1.momentum, 1, "Momentum isn't spent")
		-- Renewal heals more each turn.
		p1.regen = nil
		castAs(h, p2, "verdant_renewal", "P1")
		T.equal(p1.regen.healPerTurn, math.floor(70 * 1.3))
		-- Its own Momentum doesn't count: it takes two players.
		p2.momentum, p2.regen = 2, nil
		T.equal(find(castAs(h, p2, "verdant_renewal", "P2"), "Reaction"), nil, "own Momentum")
		T.equal(p2.regen.healPerTurn, 70)
	end)
end
