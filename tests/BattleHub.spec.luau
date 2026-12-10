--!strict
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local Lobby = require("@game/ServerScriptService/Server/Combat/Lobby")

local Remotes = CombatTypes.Remotes

type Sent = { userId: number, remote: string, payload: any }
type Harness = { hub: BattleHub.Hub, sent: { Sent }, now: number }

local function player(userId: number): BattleHub.PlayerRef
	return { UserId = userId, DisplayName = `Player{userId}` }
end

local function makeHub(): Harness
	local h: Harness = { sent = {}, now = 100 } :: any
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

local function pass(h: Harness, p: BattleHub.PlayerRef, battle: any)
	h.now += 0.5
	BattleHub.onRequest(h.hub, p, { kind = "Pass", battleId = battle.id, round = battle.round })
end

return function(T)
	T.test("starting a battle seats the players and sends each hand only to its owner", function()
		local h = makeHub()
		local a, b = player(11), player(22)
		local battle = BattleHub.startBattle(h.hub, { a, b }) :: any
		T.truthy(battle, "started")
		T.truthy(BattleHub.isBusy(h.hub, a) and BattleHub.isBusy(h.hub, b), "both busy")
		T.equal(last(sentTo(h, 11, Remotes.Snapshot)).phase, "Planning")
		T.equal(last(sentTo(h, 22, Remotes.Snapshot)).phase, "Planning")
		for _, hand in sentTo(h, 11, Remotes.PrivateHand) do
			T.equal(hand.participantId, "P1", "player 11 only ever gets P1's hand")
		end
		for _, hand in sentTo(h, 22, Remotes.PrivateHand) do
			T.equal(hand.participantId, "P2", "player 22 only ever gets P2's hand")
		end
		local again, reason = BattleHub.startBattle(h.hub, { a })
		T.equal(again, nil, "can't be in two battles")
		T.truthy(reason, "says why")
	end)

	T.test("bad payloads are refused to the sender only, with the shape reason", function()
		local h = makeHub()
		local a, outsider = player(11), player(99)
		BattleHub.startBattle(h.hub, { a })
		for _, payload in { "Cast", 42, {}, { kind = "Heal", battleId = "x" } } do
			h.now += 0.5
			BattleHub.onRequest(h.hub, a, payload)
		end
		local refusals = sentTo(h, 11, Remotes.Rejected)
		T.equal(#refusals, 4)
		T.equal(refusals[1].reason, "NotATable")
		T.equal(refusals[4].reason, "UnknownKind")
		T.equal(refusals[1].battleId, nil)
		BattleHub.onRequest(h.hub, outsider, { kind = "Pass", battleId = "anything", round = 1 })
		T.equal(last(sentTo(h, 99, Remotes.Rejected)).reason, "NotInBattle", "outsider refused")
		T.equal(#sentTo(h, 99, Remotes.Snapshot), 0, "outsider sees nothing")
	end)

	T.test("a player can't act for someone else or act twice", function()
		local h = makeHub()
		local a, b = player(11), player(22)
		local battle = BattleHub.startBattle(h.hub, { a, b }) :: any
		BattleHub.onRequest(
			h.hub,
			b,
			{ kind = "Pass", battleId = battle.id, round = battle.round, participantId = "P1" } :: any
		)
		T.equal(last(sentTo(h, 22, Remotes.Rejected)).reason, "UnexpectedField", "no picking who acts")
		pass(h, a, battle)
		T.equal(#sentTo(h, 11, Remotes.Rejected), 0, "first pass accepted")
		pass(h, a, battle)
		T.equal(last(sentTo(h, 11, Remotes.Rejected)).reason, "AlreadyActed")
		local snapshot = last(sentTo(h, 22, Remotes.Snapshot))
		T.equal(snapshot.participants[1].hasActed, true, "P2 sees P1 is ready")
	end)

	T.test("floods are dropped before any checks, without replies", function()
		local h = makeHub()
		local a = player(11)
		BattleHub.startBattle(h.hub, { a })
		for _ = 1, BattleHub.DefaultRequestLimit + 5 do
			BattleHub.onRequest(h.hub, a, "junk")
		end
		T.equal(#sentTo(h, 11, Remotes.Rejected), BattleHub.DefaultRequestLimit, "extra requests ignored")
		h.now += BattleHub.DefaultRequestWindow
		BattleHub.onRequest(h.hub, a, "junk")
		T.equal(#sentTo(h, 11, Remotes.Rejected), BattleHub.DefaultRequestLimit + 1, "answered again later")
	end)

	T.test("leaving and rejoining the server keeps the seat", function()
		local h = makeHub()
		local a, b = player(11), player(22)
		local battle = BattleHub.startBattle(h.hub, { a, b }) :: any
		BattleHub.onPlayerRemoving(h.hub, b)
		local before = #sentTo(h, 22, Remotes.Snapshot)
		pass(h, a, battle)
		T.equal(battle.round, 2, "didn't wait for the player who left")
		T.equal(#sentTo(h, 22, Remotes.Snapshot), before, "nothing sent to a player who left")
		local rejoined = player(22) -- a new Player object, same UserId
		BattleHub.onPlayerAdded(h.hub, rejoined)
		T.equal(last(sentTo(h, 22, Remotes.PrivateHand)).participantId, "P2", "hand sent on rejoin")
		T.equal(last(sentTo(h, 22, Remotes.Snapshot)).participants[2].connected, true)
	end)

	T.test("when everyone leaves, the battle is cleaned up and the seats freed", function()
		local h = makeHub()
		local a = player(11)
		BattleHub.startBattle(h.hub, { a })
		BattleHub.onPlayerRemoving(h.hub, a)
		T.equal(#h.hub.battles, 0, "battle removed")
		T.equal(BattleHub.isBusy(h.hub, a), false, "seat freed")
		T.truthy(BattleHub.startBattle(h.hub, { a }), "can start a new battle")
	end)

	T.test("planning timeouts run from the hub's tick", function()
		local h = makeHub()
		local a = player(11)
		local battle = BattleHub.startBattle(h.hub, { a }) :: any
		h.now += 31
		BattleHub.tick(h.hub)
		T.equal(battle.round, 2)
	end)

	T.test("a finished battle ends with a Cleanup snapshot and frees everyone", function()
		local h = makeHub()
		local a = player(11)
		local battle = BattleHub.startBattle(h.hub, { a }) :: any
		local guard = 0
		while battle.phase == "Planning" and guard < 100 do
			guard += 1
			pass(h, a, battle)
		end
		T.equal(battle.phase, "Finished")
		h.now = battle.deadline + 1 -- the rematch window, which opens once the last round has been shown (U23)
		BattleHub.tick(h.hub)
		T.equal(last(sentTo(h, 11, Remotes.Snapshot)).phase, "Cleanup", "client told to close")
		T.equal(BattleHub.isBusy(h.hub, a), false)
	end)

	T.test("G24: encounters name their enemies, add one per extra player, and pass their id to rewards", function()
		local solo = BattleHub.encounterEnemies("thornling_thicket", 1) :: { any }
		T.equal(#solo, 2)
		T.equal(solo[1].id, "E1")
		T.equal(solo[2].displayName, "Thornling 2")
		T.equal(solo[2].kind, "thornling")
		local duo, id = BattleHub.encounterEnemies("thornling_thicket", 2)
		T.equal(#(duo :: { any }), 3, "one more Thornling for the second player")
		T.equal(id, "thornling_thicket")
		local sentinel = BattleHub.encounterEnemies("hollow_sentinel", 2) :: { any }
		T.equal(#sentinel, 1, "the Sentinel scales itself instead")
		T.equal(sentinel[1].displayName, "Hollow Sentinel", "no number when there is only one")
		T.equal(BattleHub.encounterEnemies("nope", 1), nil)

		local h = makeHub()
		local finished = {}
		h.hub.config.onFinished = function(_, won, enemyKind)
			table.insert(finished, { won = won, kind = enemyKind })
		end
		local a = player(11)
		local battle = BattleHub.startBattle(h.hub, { a }, "thornling_thicket") :: any
		T.truthy(battle, "battle started")
		local snapshot = last(sentTo(h, 11, Remotes.Snapshot))
		local enemies = 0
		for _, p in snapshot.participants do
			if p.team == "Enemies" then
				enemies += 1
				T.equal(p.enemyKind, "thornling", "the client learns which figure to show")
			end
		end
		T.equal(enemies, 2)
		local guard = 0
		while battle.phase == "Planning" and guard < 100 do
			guard += 1
			pass(h, a, battle)
		end
		T.equal(battle.phase, "Finished")
		T.truthy(#finished >= 1, "the fight finished")
		T.equal(finished[1].kind, "thornling_thicket", "rewards are keyed by encounter")
	end)

	T.test("lobby: a lone player starts after the wait, a second player starts it right away", function()
		local started: { { BattleHub.PlayerRef } } = {}
		local lobby = Lobby.new(function(group)
			table.insert(started, group)
		end, 8, 2)
		local a, b = player(11), player(22)
		T.equal(Lobby.join(lobby, a, 0), true)
		T.equal(Lobby.join(lobby, a, 1), false, "already waiting")
		Lobby.tick(lobby, 7.9)
		T.equal(#started, 0, "still waiting for a friend")
		T.equal(Lobby.secondsLeft(lobby, 4), 4)
		Lobby.tick(lobby, 8)
		T.equal(#started, 1)
		T.equal(#started[1], 1, "solo")

		Lobby.join(lobby, a, 20)
		Lobby.join(lobby, b, 21)
		T.equal(#started, 2, "full group starts at once")
		T.equal(#started[2], 2)
		T.equal(Lobby.secondsLeft(lobby, 22), nil, "lobby empty again")

		Lobby.join(lobby, a, 30)
		Lobby.leave(lobby, a)
		Lobby.tick(lobby, 100)
		T.equal(#started, 2, "nobody left to start")
	end)

	T.test("leave: only after the fight; the leaver goes home at once, the others keep their rematch", function()
		local h = makeHub()
		local a, b = player(11), player(22)
		local battle = BattleHub.startBattle(h.hub, { a, b }) :: any
		h.now += 0.5
		BattleHub.onRequest(h.hub, a, { kind = "Leave", battleId = battle.id })
		T.equal(last(sentTo(h, 11, Remotes.Rejected)).reason, "WrongPhase", "no leaving mid-fight")
		T.truthy(BattleHub.isBusy(h.hub, a), "still seated")

		battle.byId.E1.health = 0
		pass(h, a, battle)
		pass(h, b, battle)
		T.equal(battle.phase, "Finished")
		h.now += 0.5
		BattleHub.onRequest(h.hub, b, { kind = "Rematch", battleId = battle.id })
		local before = #sentTo(h, 11, Remotes.Snapshot)
		h.now += 0.5
		BattleHub.onRequest(h.hub, a, { kind = "Leave", battleId = battle.id })
		local mine = sentTo(h, 11, Remotes.Snapshot)
		T.equal(#mine, before + 1, "one closing snapshot for the leaver")
		T.equal(last(mine).phase, "Cleanup", "it closes their battle screen")
		T.equal(BattleHub.isBusy(h.hub, a), false, "free to use a start point again")
		T.equal(battle.phase, "Planning", "the other player's rematch starts without the leaver")
		T.equal(last(sentTo(h, 22, Remotes.Snapshot)).phase, "Planning")
		T.equal(#sentTo(h, 11, Remotes.Snapshot), before + 1, "nothing more reaches the leaver")
		BattleHub.onPlayerRemoving(h.hub, a)
		BattleHub.onPlayerAdded(h.hub, a)
		T.equal(BattleHub.isBusy(h.hub, a), false, "rejoining doesn't put them back in")
	end)

	T.test("leave: the last player leaving cleans the battle up", function()
		local h = makeHub()
		local a = player(11)
		local battle = BattleHub.startBattle(h.hub, { a }) :: any
		battle.byId.E1.health = 0
		pass(h, a, battle)
		h.now += 0.5
		BattleHub.onRequest(h.hub, a, { kind = "Leave", battleId = "battle-other" })
		T.equal(last(sentTo(h, 11, Remotes.Rejected)).reason, "WrongBattle")
		h.now += 0.5
		BattleHub.onRequest(h.hub, a, { kind = "Leave", battleId = battle.id })
		T.equal(battle.phase, "Cleanup", "battle over")
		T.equal(#h.hub.battles, 0, "and removed")
		T.equal(BattleHub.isBusy(h.hub, a), false)
	end)

	T.test("P10a: a Leave right after a burst of requests still counts: no ghost blocks the rematch", function()
		local h = makeHub()
		local a, b = player(11), player(22)
		local battle = BattleHub.startBattle(h.hub, { a, b }) :: any
		battle.byId.E1.health = 0
		pass(h, a, battle)
		pass(h, b, battle)
		T.equal(battle.phase, "Finished")
		BattleHub.onRequest(h.hub, b, { kind = "Rematch", battleId = battle.id })
		-- Player a spams the battle up to its own limit (under the hub's flood limit), then leaves.
		for _ = 1, battle.rateLimitCount do
			BattleHub.onRequest(h.hub, a, { kind = "Pass", battleId = battle.id, round = battle.round })
		end
		T.equal(last(sentTo(h, 11, Remotes.Rejected)).reason, "RateLimited", "the battle's own limit is reached")
		BattleHub.onRequest(h.hub, a, { kind = "Leave", battleId = battle.id })
		T.equal(BattleHub.isBusy(h.hub, a), false, "the leaver is free")
		T.equal(battle.byId.P1.connected, false, "and the battle no longer counts them")
		T.equal(battle.phase, "Planning", "so the other player's rematch starts")
	end)
end
