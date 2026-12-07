--!strict
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local Deck = require("@game/ServerScriptService/Server/Gameplay/Deck")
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
		T.equal(hit.amount, 160, "minimum roll")
		T.equal(e.health, before - 160)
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
		T.equal(e.burns[1].turnsLeft, 2)
		for _ = 1, 2 do
			h.now += 1
			Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b1", round = h.battle.round })
		end
		T.equal(#e.burns, 0, "expired after 3 ticks")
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
		T.equal(enemy.health, BattleRules.enemyHealth(1) - 260)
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
end
