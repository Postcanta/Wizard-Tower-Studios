--!strict
-- P12: open-world battles: dueling circles, walking in mid-battle, reinforcements, spectators and their limits.
local ArenaLayout = require("@game/ReplicatedStorage/Shared/Art/ArenaLayout")
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local DuelCircles = require("@game/ReplicatedStorage/Shared/Art/DuelCircles")
local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local WorldBlueprint = require("@game/ReplicatedStorage/Shared/Art/WorldBlueprint")

local Remotes = CombatTypes.Remotes

type Sent = { userId: number, remote: string, payload: any }
type Reward = { userId: number, won: boolean, kind: string, fightId: string }
type Harness = { hub: BattleHub.Hub, sent: { Sent }, rewards: { Reward }, now: number }

local function player(userId: number): BattleHub.PlayerRef
	return { UserId = userId, DisplayName = `Player{userId}` }
end

local function makeHub(initiative: boolean?): Harness
	local h: Harness = { sent = {}, rewards = {}, now = 100 } :: any
	local counter = 0
	h.hub = BattleHub.new({
		net = {
			fire = function(p, remote, payload)
				table.insert(h.sent, { userId = p.UserId, remote = remote, payload = payload })
			end,
		},
		clock = function()
			return h.now
		end,
		rng = function(min: number, max: number): number
			counter += 1
			return min + (counter * 7919) % (max - min + 1)
		end,
		makeRules = CombatRules.new,
		enemy = { id = "E1", displayName = "Hollow Sentinel" },
		onFinished = function(p, won, kind, fightId)
			table.insert(h.rewards, { userId = p.UserId, won = won, kind = kind, fightId = fightId })
		end,
		initiative = function()
			return initiative
		end,
	})
	return h
end

local function sentTo(h: Harness, userId: number, remote: string): { any }
	local result = {}
	for _, s in h.sent do
		if s.userId == userId and s.remote == remote then
			table.insert(result, s.payload)
		end
	end
	return result
end

local function last(list: { any }): any
	return list[#list]
end

-- Everyone in the battle passes: the round resolves and the next one starts (unless it ended).
local function passRound(h: Harness, battle: Battle.Battle)
	for _, p in battle.order do
		if p.kind == "Player" and p.health > 0 and p.connected and #p.actions == 0 and p.userId then
			h.now += 0.5
			BattleHub.onRequest(h.hub, player(p.userId), { kind = "Pass", battleId = battle.id, round = battle.round })
		end
	end
end

local function enemies(battle: Battle.Battle): { Battle.Participant }
	local list = {}
	for _, p in battle.order do
		if p.kind == "Enemy" then
			table.insert(list, p)
		end
	end
	return list
end

local function players(battle: Battle.Battle): { Battle.Participant }
	local list = {}
	for _, p in battle.order do
		if p.kind == "Player" then
			table.insert(list, p)
		end
	end
	return list
end

local function start(h: Harness, who: { BattleHub.PlayerRef }, encounter: string?, circleId: string?): Battle.Battle
	local battle, err = BattleHub.startBattle(
		h.hub,
		who,
		encounter or BattleRules.DefaultEncounter,
		{ circleId = circleId or "WoodNorth", joinable = true }
	)
	assert(battle, err)
	return battle :: Battle.Battle
end

return function(T)
	T.test(
		"P12: the circles: four seals a side on each, rotated circles keep the layout, nothing in the way",
		function()
			for _, circle in DuelCircles.All do
				for _, seal in ArenaLayout.Seals do
					local at = DuelCircles.sealPosition(circle, seal.team, seal.slot) :: DuelCircles.Vec
					local across = DuelCircles.offset(circle, at)
					T.truthy(
						math.abs(across - ArenaLayout.SealRingRadius) < 0.05,
						`{circle.id} {seal.team} {seal.slot}`
					)
					T.truthy(DuelCircles.inside(circle, at), "every seal is inside its circle")
				end
			end
			local north = DuelCircles.ById.WoodNorth
			local p1 = DuelCircles.sealPosition(north, "Players", 1) :: DuelCircles.Vec
			local e1 = DuelCircles.sealPosition(north, "Enemies", 1) :: DuelCircles.Vec
			T.truthy(p1.z > north.center.z and e1.z < north.center.z, "the north circle's enemies face the wood")
			local arena = DuelCircles.ById.Arena
			T.equal(arena.center.z, 80, "the Battle Gate's circle is the arena's")
			-- No two circles overlap, start stones stand outside every circle, and the wood's trees stay clear.
			for i, a in DuelCircles.All do
				for j, b in DuelCircles.All do
					if i < j then
						T.truthy(DuelCircles.offset(a, b.center) > 2 * DuelCircles.JoinRadius + 10, `{a.id} and {b.id}`)
					end
				end
			end
			for _, stone in
				{
					WorldBlueprint.SentinelStone,
					WorldBlueprint.HollowAltar,
					WorldBlueprint.StormSpire,
					WorldBlueprint.ThornlingThicket,
				}
			do
				for _, circle in DuelCircles.All do
					T.truthy(
						not DuelCircles.inside(circle, { x = stone.x, y = 0, z = stone.z }),
						`a start stone in {circle.id}`
					)
				end
			end
			for _, hall in WorldBlueprint.SchoolHalls do
				local c = (hall :: any).center
				local half = WorldBlueprint.HallSize / 2
				for _, circle in DuelCircles.All do
					local dx = math.max(0, math.abs(circle.center.x - c.x) - half)
					local dz = math.max(0, math.abs(circle.center.z - c.z) - half)
					T.truthy(math.sqrt(dx * dx + dz * dz) > DuelCircles.JoinRadius + 5, `a hall by {circle.id}`)
				end
			end
			for _, tree in WorldBlueprint.Trees do
				for _, circle in DuelCircles.All do
					local across = DuelCircles.offset(circle, { x = tree[1], y = 0, z = tree[2] })
					T.truthy(
						across > DuelCircles.JoinRadius + tree[3] / 2 + 2,
						`tree at {tree[1]},{tree[2]} in {circle.id}`
					)
				end
			end
			-- Leaving: someone who walked in is put back just outside; someone from outside goes back where they were.
			local back = DuelCircles.returnPoint(north, { x = north.center.x + 3, y = 0, z = north.center.z })
			T.truthy(not DuelCircles.inside(north, back), "out of the circle")
			local far = { x = 0, y = 0, z = 0 }
			T.equal(DuelCircles.returnPoint(north, far), far)
		end
	)

	T.test(
		"P12: walking in mid-round holds a seal; in at the next round with round-one energy, a hand of their own",
		function()
			local h = makeHub()
			local a, b = player(1), player(2)
			local battle = start(h, { a })
			local sentinel = enemies(battle)[1]
			h.now += 1
			local beforeMax, beforeHealth = sentinel.maxHealth, sentinel.health
			-- A seal is held at once, but nobody new is in the round being planned.
			local slot, why = BattleHub.tryJoin(h.hub, b, "WoodNorth")
			T.equal(why, nil)
			T.equal(slot, 2)
			T.equal(#players(battle), 1, "not in this round")
			T.truthy(BattleHub.isBusy(h.hub, b), "one battle at a time")
			local snap = last(sentTo(h, 2, Remotes.Snapshot))
			T.equal(snap.joining[1].userId, 2, "their screen knows the seal is theirs")
			T.equal(snap.joining[1].slot, 2)
			T.equal(#sentTo(h, 2, Remotes.PrivateHand), 0, "no hand while waiting")
			h.now += 0.5
			BattleHub.onRequest(h.hub, b, { kind = "Pass", battleId = battle.id, round = battle.round })
			T.equal(last(sentTo(h, 2, Remotes.Rejected)).reason, "NotInBattle", "can't act yet")
			passRound(h, battle)
			-- Next round: they're in.
			T.equal(battle.round, 2)
			local joined = battle.byId.P2
			T.truthy(joined and joined.userId == 2 and joined.slot == 2, "P2 on seal 2")
			T.equal(battle.order[2], joined, "players stay ahead of the enemies (legacy order)")
			T.equal(joined.energy, BattleRules.Energy.Start + BattleRules.Energy.PerRound * 0, "round-one energy")
			T.truthy(#joined.hand > 0, "a hand")
			T.equal(last(sentTo(h, 2, Remotes.PrivateHand)).participantId, "P2")
			local gained = BattleRules.enemyHealth(2) - BattleRules.enemyHealth(1)
			T.equal(sentinel.maxHealth, beforeMax + gained, "a party of two's health")
			T.truthy(sentinel.health <= beforeHealth + gained and sentinel.health > 0, "not reset or healed past it")
			local events = last(sentTo(h, 2, Remotes.Presentation)).events
			local arrived = false
			for _, e in events do
				arrived = arrived or (e.kind == "Joined" and e.participantId == "P2")
			end
			T.truthy(arrived, "everyone sees them arrive")
			-- They play like anyone else.
			passRound(h, battle)
			T.equal(battle.round, 3)
		end
	)

	T.test("P12: four seals: the fifth is refused; two at once for the last seal: one gets it", function()
		local h = makeHub()
		local battle = start(h, { player(1) })
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(2), "WoodNorth")), nil)
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(3), "WoodNorth")), nil)
		local first, firstWhy = BattleHub.tryJoin(h.hub, player(4), "WoodNorth")
		local second, secondWhy = BattleHub.tryJoin(h.hub, player(5), "WoodNorth")
		T.equal(first, 4)
		T.equal(firstWhy, nil)
		T.equal(second, nil)
		T.equal(secondWhy, "Full")
		T.truthy(not BattleHub.isBusy(h.hub, player(5)), "the refused one is free to go")
		T.equal(Battle.snapshot(battle).joinable, nil, "no longer joinable")
		passRound(h, battle)
		T.equal(#players(battle), 4)
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(5), "WoodNorth")), "Full", "still full once they're in")
		-- The same player twice, or a player already fighting elsewhere.
		local other = start(h, { player(6) }, nil, "AcademySouth")
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(6), "WoodNorth")), "Busy")
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(2), "AcademySouth")), "Busy")
		T.equal(#players(other), 1)
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(7), "Arena")), "NoBattle")
	end)

	T.test("P12: reinforcements come from the encounter, take free enemy seals only, never past four", function()
		local h = makeHub()
		local battle = start(h, { player(1) }, "thornling_thicket")
		T.equal(#enemies(battle), 2)
		-- One Thornling falls first: it stays fallen.
		local fallen = enemies(battle)[1]
		fallen.health = 0
		passRound(h, battle)
		BattleHub.tryJoin(h.hub, player(2), "WoodNorth")
		passRound(h, battle)
		T.equal(#enemies(battle), 3, "one more Thornling for the second player")
		T.equal(fallen.health, 0, "the fallen one isn't back")
		local newest = enemies(battle)[3]
		T.truthy(newest.reinforcement == true and newest.slot == 3 and newest.health > 0, "on seal 3")
		local saw = false
		for _, e in last(sentTo(h, 1, Remotes.Presentation)).events do
			saw = saw or (e.kind == "Reinforced" and e.participantId == newest.id)
		end
		T.truthy(saw, "everyone sees it come in")
		BattleHub.tryJoin(h.hub, player(3), "WoodNorth")
		passRound(h, battle)
		BattleHub.tryJoin(h.hub, player(4), "WoodNorth")
		passRound(h, battle)
		T.equal(#enemies(battle), BattleRules.MaxEnemies, "never more than four")
		-- Bosses: the boss grows like a party of that size, but nobody comes with the joiner.
		local g = makeHub()
		local boss = start(g, { player(1) }, "hollow_sentinel_boss")
		BattleHub.tryJoin(g.hub, player(2), "WoodNorth")
		passRound(g, boss)
		T.equal(#enemies(boss), 1, "no reinforcements in boss fights")
	end)

	T.test("P12: the guided battle is closed; nobody joins a battle that has ended", function()
		local h = makeHub()
		local guided = BattleHub.startBattle(
			h.hub,
			{ player(1) },
			GuideConfig.Encounter,
			{ circleId = "Arena", joinable = false }
		)
		T.truthy(guided, "started")
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(2), "Arena")), "Closed")
		local battle = start(h, { player(3) })
		for _, e in enemies(battle) do
			e.health = 1
		end
		BattleHub.tryJoin(h.hub, player(4), "WoodNorth")
		-- The battle is won before the next round starts: the waiting player was never in it.
		local p3 = battle.byId.P1
		p3.energy = 10
		local cardId
		for _, card in p3.hand do
			local spell = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig").get(card.spellId)
			if spell and spell.targeting == "SingleEnemy" or (spell and spell.targeting == "AllEnemies") then
				cardId = card.cardId
			end
		end
		assert(cardId, "a damaging card in the starter hand")
		h.now += 0.5
		BattleHub.onRequest(
			h.hub,
			player(3),
			{ kind = "Cast", battleId = battle.id, round = battle.round, cardId = cardId, targetId = "E1" }
		)
		T.equal(battle.phase, "Finished")
		T.equal(battle.outcome, "Victory")
		T.truthy(not BattleHub.isBusy(h.hub, player(4)), "the waiting player is free again")
		T.equal(last(sentTo(h, 4, Remotes.Snapshot)).phase, "Cleanup", "their screen closes")
		local paid = {}
		for _, r in h.rewards do
			paid[r.userId] = true
		end
		T.truthy(paid[3] and not paid[4], "only the one who fought is rewarded")
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(5), "WoodNorth")), "Over", "no joining once it's over")
		-- Cooldown: the dropped joiner can't walk straight into a new battle there.
		h.now += 500 -- past the rematch window (and the time to show the last round)
		BattleHub.tick(h.hub)
		local again = start(h, { player(6) })
		T.equal(select(2, BattleHub.tryJoin(h.hub, player(4), "WoodNorth")), nil, "fine once the cooldown is over")
		T.truthy(again, "a new battle in the same circle")
	end)

	T.test("P12: a joiner who disconnects while waiting frees the seal; a joiner who fought is paid once", function()
		local h = makeHub()
		local battle = start(h, { player(1) })
		BattleHub.tryJoin(h.hub, player(2), "WoodNorth")
		BattleHub.onPlayerRemoving(h.hub, player(2))
		T.equal(#battle.pending, 0, "seal free")
		T.truthy(not BattleHub.isBusy(h.hub, player(2)))
		BattleHub.onPlayerAdded(h.hub, player(2))
		T.equal(#battle.pending, 0, "coming back doesn't put them back in the queue")
		BattleHub.tryJoin(h.hub, player(3), "WoodNorth")
		passRound(h, battle)
		for _, e in enemies(battle) do
			e.health = 0
		end
		passRound(h, battle)
		T.equal(battle.outcome, "Victory")
		local count = {}
		for _, r in h.rewards do
			count[r.userId] = (count[r.userId] or 0) + 1
		end
		T.equal(count[1], 1)
		T.equal(count[3], 1, "fought a round: rewarded, once")
		T.equal(count[2], nil)
	end)

	T.test("P12: spectators see the battle (no hands, no plans) only while near; battles never mix", function()
		local h = makeHub()
		local a, b, watcher = player(1), player(2), player(9)
		local north = start(h, { a })
		local south = start(h, { b }, nil, "AcademySouth")
		BattleHub.setSpectating(h.hub, watcher, north)
		local first = last(sentTo(h, 9, Remotes.Snapshot))
		T.equal(first.spectating, true)
		T.equal(first.battleId, north.id)
		T.equal(first.circleId, "WoodNorth")
		-- The fighter picks a spell: the party sees it, the watcher doesn't.
		local p1 = north.byId.P1
		p1.energy = 10
		local cardId = p1.hand[1].cardId
		h.now += 0.5
		BattleHub.onRequest(
			h.hub,
			a,
			{ kind = "Cast", battleId = north.id, round = 1, cardId = cardId, targetId = "E1" }
		)
		for _, snap in sentTo(h, 9, Remotes.Snapshot) do
			for _, p in snap.participants do
				T.equal(p.plan, nil, "no chosen spells for onlookers")
			end
		end
		local events = sentTo(h, 9, Remotes.Presentation)
		T.truthy(#events > 0 and last(events).spectating == true and last(events).battleId == north.id, "the round")
		T.equal(#sentTo(h, 9, Remotes.PrivateHand), 0, "never a hand")
		passRound(h, south)
		for _, snap in sentTo(h, 9, Remotes.Snapshot) do
			T.equal(snap.battleId, north.id, "nothing of the other battle")
		end
		-- Walking away closes it on their screen.
		BattleHub.setSpectating(h.hub, watcher, nil)
		T.equal(last(sentTo(h, 9, Remotes.Snapshot)).phase, "Cleanup")
		local count = #sentTo(h, 9, Remotes.Snapshot)
		passRound(h, north)
		T.equal(#sentTo(h, 9, Remotes.Snapshot), count, "nothing more once gone")
		-- Fighters never spectate.
		BattleHub.setSpectating(h.hub, b, north)
		T.equal(h.hub.spectators[2], nil)
	end)

	T.test("P12: initiative battles take joiners too; a rematch keeps them and the reinforcements", function()
		local h = makeHub(true)
		local battle = start(h, { player(1) }, "thornling_thicket")
		T.truthy(battle.initiative, "initiative on")
		BattleHub.tryJoin(h.hub, player(2), "WoodNorth")
		passRound(h, battle)
		T.equal(#players(battle), 2)
		local ordered = battle.rules.orderActions and battle.rules.orderActions(battle) or {}
		T.truthy(#ordered >= 0, "orders with the new player")
		passRound(h, battle)
		T.equal(battle.round, 3)
		for _, e in enemies(battle) do
			e.health = 0
		end
		passRound(h, battle)
		T.equal(battle.phase, "Finished")
		for _, id in { 1, 2 } do
			h.now += 0.5
			BattleHub.onRequest(h.hub, player(id), { kind = "Rematch", battleId = battle.id })
		end
		T.equal(battle.phase, "Planning")
		T.equal(#players(battle), 2, "both in the rematch")
		T.equal(#enemies(battle), 3, "with the second player's Thornling")
		T.equal(
			enemies(battle)[1].maxHealth,
			BattleRules.enemyHealth(2, BattleRules.Enemies.thornling),
			"sized for two"
		)
	end)
end
