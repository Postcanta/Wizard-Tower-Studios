--!strict
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")

type Battle = Battle.Battle
type Participant = Battle.Participant

-- Stand-in gameplay rules (real ones are G10): every card is "strike", costs 1 and deals `damage`.
-- Players start with 100 health and 3 cards; the enemy has `enemyHealth` and always strikes the first living player.
local function stubRules(options: { damage: number?, enemyHealth: number?, burnPerRound: number? }?)
	local opts = options or {}
	local damage = opts.damage or 40
	local rules: Battle.Rules = {
		setup = function(battle: Battle)
			for _, p in battle.order do
				p.maxHealth = if p.kind == "Enemy" then opts.enemyHealth or 100 else 100
				p.health = p.maxHealth
				p.energy = 3
				for _ = 1, 3 do
					table.insert(p.hand, { cardId = Battle.newCardId(battle), spellId = "strike" })
				end
			end
		end,
		startRound = function(battle: Battle)
			for _, p in battle.order do
				p.energy += 1
			end
			return {}
		end,
		checkCast = function(battle: Battle, caster: Participant, intent)
			local inHand = false
			for _, card in caster.hand do
				inHand = inHand or card.cardId == intent.cardId
			end
			if not inHand then
				return "NotInHand"
			end
			local target = Battle.participant(battle, intent.targetId)
			if not target or target.team == caster.team or target.health <= 0 then
				return "BadTarget"
			end
			return nil
		end,
		chooseEnemyActions = function(battle: Battle, _enemy: Participant)
			local targets = Battle.living(battle, "Players")
			return {
				{
					kind = "Cast",
					battleId = battle.id,
					round = battle.round,
					cardId = "enemy",
					targetId = targets[1].id,
				},
			}
		end,
		resolveCast = function(battle: Battle, caster: Participant, intent)
			local target = Battle.participant(battle, intent.targetId) :: Participant
			if target.health <= 0 then
				return {}
			end
			target.health = math.max(0, target.health - damage)
			return {
				{ kind = "SpellCast", casterId = caster.id, spellId = "strike", targetId = target.id },
				{ kind = "Damage", sourceId = caster.id, targetId = target.id, amount = damage, absorbed = 0 },
			}
		end,
		endRound = function(battle: Battle)
			local events = {}
			if opts.burnPerRound then
				for _, p in Battle.living(battle, "Enemies") do
					p.health = math.max(0, p.health - opts.burnPerRound)
					table.insert(
						events,
						{ kind = "StatusTick", targetId = p.id, status = "Burn", amount = opts.burnPerRound } :: any
					)
				end
			end
			return events
		end,
		cardCost = function(_spellId: string)
			return 1
		end,
	}
	return rules
end

type Harness = {
	battle: Battle,
	now: number,
	snapshots: { any },
	hands: { { id: string, hand: any } },
	batches: { any },
	finished: { string },
	cleanups: number,
}

local function makeBattle(playerCount: number, rules: Battle.Rules, extra: { [string]: any }?): Harness
	local h: Harness = { now = 1000, snapshots = {}, hands = {}, batches = {}, finished = {}, cleanups = 0 } :: any
	local players = {}
	for i = 1, playerCount do
		table.insert(players, { id = `P{i}`, userId = i, displayName = `Player {i}` })
	end
	local seed = 0
	local config: Battle.Config = {
		battleId = "b1",
		players = players,
		enemies = { { id = "E1", displayName = "Hollow Sentinel" } },
		rules = rules,
		clock = function()
			return h.now
		end,
		rng = function(min: number, max: number)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return min + seed % (max - min + 1)
		end,
		callbacks = {
			snapshot = function(s)
				table.insert(h.snapshots, s)
			end,
			hand = function(id, hand)
				table.insert(h.hands, { id = id, hand = hand })
			end,
			presentation = function(batch)
				table.insert(h.batches, batch)
			end,
			finished = function(outcome)
				table.insert(h.finished, outcome)
			end,
			cleanup = function()
				h.cleanups += 1
			end,
		},
	}
	for key, value in extra or {} do
		(config :: any)[key] = value
	end
	h.battle = Battle.new(config)
	return h
end

local function cast(h: Harness, playerId: string, targetId: string?): string?
	local p = Battle.participant(h.battle, playerId) :: Participant
	return Battle.submit(h.battle, playerId, {
		kind = "Cast",
		battleId = "b1",
		round = h.battle.round,
		cardId = p.hand[1].cardId,
		targetId = targetId or "E1",
	})
end

local function pass(h: Harness, playerId: string): string?
	return Battle.submit(h.battle, playerId, { kind = "Pass", battleId = "b1", round = h.battle.round })
end

-- Events of the most recent Resolve batch.
local function resolveEvents(h: Harness): { any }
	for i = #h.batches, 1, -1 do
		local first = h.batches[i].events[1]
		if first.kind == "PhaseChanged" and first.phase == "Resolve" then
			return h.batches[i].events
		end
	end
	error("no resolve batch")
end

local function lastBatchKinds(h: Harness): { string }
	local kinds = {}
	for _, event in resolveEvents(h) do
		table.insert(kinds, event.kind)
	end
	return kinds
end

return function(T)
	T.test("start: round 1 planning with a server deadline; each hand goes only to its owner", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		T.equal(h.battle.phase, "Planning")
		T.equal(h.battle.round, 1)
		T.equal(h.battle.deadline, 1030, "deadline")
		local snapshot = h.snapshots[#h.snapshots]
		T.equal(snapshot.phase, "Planning")
		T.equal(#snapshot.participants, 3)
		for _, p in snapshot.participants do
			T.equal((p :: any).hand, nil, "no hand in snapshot")
		end
		T.equal(#h.hands, 2, "one hand per player")
		T.equal(h.hands[1].id, "P1")
		T.equal(h.hands[1].hand.participantId, "P1")
		T.equal(h.hands[2].hand.participantId, "P2")
		T.equal(#h.hands[1].hand.cards, 3)
	end)

	T.test("P10h: a player's school is in the snapshot (their seal's color); enemies have none", function()
		local h = makeBattle(1, stubRules(), {
			players = { { id = "P1", userId = 1, displayName = "Player 1", loadout = { school = "Glacier" } } },
		})
		Battle.start(h.battle)
		local snapshot = h.snapshots[#h.snapshots]
		for _, p in snapshot.participants do
			T.equal(p.school, if p.kind == "Player" then "Glacier" else nil, `{p.id} school`)
		end
	end)

	T.test("card ids are unique and do not follow deck order", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		local seen = {}
		for _, p in h.battle.order do
			for _, card in p.hand do
				T.truthy(string.match(card.cardId, "^c%-%x%x%x%x%x%x$"), card.cardId)
				T.truthy(not seen[card.cardId], "unique")
				seen[card.cardId] = true
			end
		end
	end)

	T.test("rejects requests that break the rules of the round", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		T.equal(Battle.submit(h.battle, "P9", { kind = "Pass", battleId = "b1", round = 1 }), "NotInBattle")
		T.equal(Battle.submit(h.battle, "E1", { kind = "Pass", battleId = "b1", round = 1 }), "NotInBattle")
		T.equal(Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b2", round = 1 }), "WrongBattle")
		T.equal(Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b1", round = 2 }), "WrongRound")
		T.equal(Battle.submit(h.battle, "P1", { kind = "Rematch", battleId = "b1" }), "WrongPhase")
		T.equal(
			Battle.submit(
				h.battle,
				"P1",
				{ kind = "Cast", battleId = "b1", round = 1, cardId = "c-zzz", targetId = "E1" }
			),
			"NotInHand"
		)
		h.now += Battle.DefaultRateLimitWindow -- stay under the rate limit
		T.equal(cast(h, "P1", "P2"), "BadTarget", "can't strike an ally")
		T.equal(cast(h, "P1"), nil, "valid cast accepted")
		T.equal(pass(h, "P1"), "AlreadyActed")
		T.equal(h.battle.phase, "Planning", "still waiting for P2")
		local snapshot = h.snapshots[#h.snapshots]
		T.equal(snapshot.participants[1].hasActed, true, "P1 shown as ready")
		T.equal(snapshot.participants[2].hasActed, false)
	end)

	T.test("resolves once everyone has acted: players by slot, then the enemy", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		T.equal(pass(h, "P2"), nil)
		T.equal(cast(h, "P1"), nil)
		T.equal(h.battle.round, 2, "next round started")
		T.equal(h.battle.phase, "Planning")
		local kinds = lastBatchKinds(h)
		T.equal(table.concat(kinds, ","), "PhaseChanged,SpellCast,Damage,Passed,SpellCast,Damage,PhaseChanged")
		local events = resolveEvents(h)
		T.equal(events[2].casterId, "P1")
		T.equal(events[5].casterId, "E1")
		T.equal((Battle.participant(h.battle, "E1") :: Participant).health, 60)
		T.equal((Battle.participant(h.battle, "P1") :: Participant).health, 60)
	end)

	T.test("timeout: players who did not act pass when the deadline passes", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		T.equal(cast(h, "P1"), nil)
		h.now = 1029
		Battle.tick(h.battle)
		T.equal(h.battle.round, 1, "not yet")
		h.now = 1030
		Battle.tick(h.battle)
		T.equal(h.battle.round, 2, "resolved at the deadline")
		local passed = false
		for _, event in resolveEvents(h) do
			passed = passed or (event.kind == "Passed" and event.participantId == "P2")
		end
		T.truthy(passed, "P2 passed")
		T.equal(h.battle.deadline, 1060, "new deadline")
	end)

	T.test("U23: the planning timer and rematch window wait while clients show the round", function()
		local asked = 0
		local h = makeBattle(1, stubRules({ enemyHealth = 40 }), {
			playbackSeconds = function(_events)
				asked += 1
				return 4
			end,
		})
		Battle.start(h.battle)
		T.equal(h.battle.deadline, 1000 + 4 + 30, "round 1: its start is shown first")
		T.equal(pass(h, "P1"), nil)
		-- P5: P1 passed at once, while round 1's start (4) was still showing: that, the resolve and the next start come first.
		T.equal(
			h.battle.deadline,
			1000 + 4 + 4 + 4 + 30,
			"round 2: the rest of round 1, the resolve and the next start"
		)
		T.equal(cast(h, "P1", "E1"), nil)
		T.equal(h.battle.phase, "Finished")
		T.equal(
			h.battle.deadline,
			1000 + 4 + 4 + 4 + 4 + Battle.DefaultRematchSeconds,
			"rematch window opens after everything sent so far, final blow included"
		)
		T.truthy(asked >= 4, "asked about every batch")
	end)

	T.test("victory stops resolution; later actors do not act", function()
		local h = makeBattle(2, stubRules({ enemyHealth = 40 }))
		Battle.start(h.battle)
		T.equal(cast(h, "P1"), nil)
		T.equal(cast(h, "P2"), nil)
		T.equal(h.battle.phase, "Finished")
		T.equal(h.battle.outcome, "Victory")
		local kinds = table.concat(lastBatchKinds(h), ",")
		T.equal(kinds, "PhaseChanged,SpellCast,Damage,Defeated,PhaseChanged,BattleEnded")
		T.equal(h.finished[1], "Victory")
		T.equal(h.snapshots[#h.snapshots].outcome, "Victory")
		T.equal(h.battle.deadline, 1000 + Battle.DefaultRematchSeconds, "rematch window")
	end)

	T.test("end-of-round effects can win the battle", function()
		local h = makeBattle(1, stubRules({ damage = 10, enemyHealth = 30, burnPerRound = 25 }))
		Battle.start(h.battle)
		T.equal(cast(h, "P1"), nil)
		T.equal(h.battle.outcome, "Victory")
	end)

	T.test("defeat when every player falls, and defeated players can't act", function()
		local h = makeBattle(2, stubRules({ damage = 100 }))
		Battle.start(h.battle)
		T.equal(pass(h, "P1"), nil)
		T.equal(pass(h, "P2"), nil)
		T.equal((Battle.participant(h.battle, "P1") :: Participant).health, 0, "enemy struck P1")
		T.equal(h.battle.round, 2)
		T.equal(pass(h, "P1"), "Defeated")
		T.equal(pass(h, "P2"), nil, "P2 alone is enough to resolve")
		T.equal(h.battle.outcome, "Defeat")
	end)

	T.test("defeat when the round limit runs out", function()
		local h = makeBattle(1, stubRules({ damage = 1 }), { maxRounds = 2 })
		Battle.start(h.battle)
		T.equal(pass(h, "P1"), nil)
		T.equal(pass(h, "P1"), nil)
		T.equal(h.battle.outcome, "Defeat")
	end)

	T.test("disconnects: the leaver passes; if everyone leaves, the battle cleans up", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		T.equal(cast(h, "P1"), nil)
		Battle.setConnected(h.battle, "P2", false)
		T.equal(h.battle.round, 2, "resolved without waiting for P2")
		T.equal(h.snapshots[#h.snapshots].participants[2].connected, false)
		local handsBefore = #h.hands
		Battle.setConnected(h.battle, "P2", true)
		T.equal(h.hands[#h.hands].id, "P2", "rejoiner gets their hand")
		T.truthy(#h.hands > handsBefore)
		Battle.setConnected(h.battle, "P1", false)
		Battle.setConnected(h.battle, "P2", false)
		T.equal(h.battle.phase, "Cleanup")
		T.equal(h.cleanups, 1)
		T.equal(pass(h, "P1"), "WrongPhase", "nothing accepted after cleanup")
	end)

	T.test("rematch restarts once every connected player asks", function()
		local h = makeBattle(2, stubRules({ enemyHealth = 40 }))
		Battle.start(h.battle)
		local firstCard = (Battle.participant(h.battle, "P1") :: Participant).hand[1].cardId
		cast(h, "P1")
		cast(h, "P2")
		T.equal(h.battle.outcome, "Victory")
		T.equal(Battle.submit(h.battle, "P1", { kind = "Rematch", battleId = "b1" }), nil)
		T.equal(h.battle.phase, "Finished", "waiting for P2")
		T.equal(Battle.submit(h.battle, "P2", { kind = "Rematch", battleId = "b1" }), nil)
		T.equal(h.battle.phase, "Planning")
		T.equal(h.battle.round, 1)
		T.equal(h.battle.outcome, nil)
		local enemy = Battle.participant(h.battle, "E1") :: Participant
		T.equal(enemy.health, 40, "enemy restored")
		T.equal(enemy.defeated, false)
		T.truthy((Battle.participant(h.battle, "P1") :: Participant).hand[1].cardId ~= firstCard, "fresh card ids")
	end)

	T.test("rematch window closing cleans up", function()
		local h = makeBattle(1, stubRules({ enemyHealth = 40 }))
		Battle.start(h.battle)
		cast(h, "P1")
		h.now += Battle.DefaultRematchSeconds
		Battle.tick(h.battle)
		T.equal(h.battle.phase, "Cleanup")
		T.equal(h.cleanups, 1)
	end)

	T.test("a player leaving after the others asked for a rematch starts it", function()
		local h = makeBattle(2, stubRules({ enemyHealth = 40 }))
		Battle.start(h.battle)
		cast(h, "P1")
		cast(h, "P2")
		Battle.submit(h.battle, "P1", { kind = "Rematch", battleId = "b1" })
		Battle.setConnected(h.battle, "P2", false)
		T.equal(h.battle.phase, "Planning")
	end)

	T.test("rate limit: too many requests in a short time are refused", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		for i = 1, Battle.DefaultRateLimitCount do
			T.equal(
				Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b1", round = 99 }),
				"WrongRound",
				`request {i}`
			)
		end
		T.equal(pass(h, "P1"), "RateLimited")
		h.now += Battle.DefaultRateLimitWindow
		T.equal(pass(h, "P1"), nil, "allowed again after the window")
	end)

	T.test("message sequence numbers always increase", function()
		local h = makeBattle(2, stubRules())
		Battle.start(h.battle)
		cast(h, "P1")
		cast(h, "P2")
		local last = 0
		local all = {}
		for _, s in h.snapshots do
			table.insert(all, s.seq)
		end
		for _, b in h.batches do
			table.insert(all, b.seq)
		end
		for _, entry in h.hands do
			table.insert(all, entry.hand.seq)
		end
		table.sort(all)
		for _, seq in all do
			T.truthy(seq > last, "unique and increasing")
			last = seq
		end
	end)
end
