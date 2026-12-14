--!strict
-- Battle hub (T11). Owner: T. Connects battles to players: starts battles, routes each request to the right
-- battle, and sends every message only to the players allowed to see it. No Roblox services in here (they are
-- passed in), so it runs in tests; CombatServer.server.luau supplies the real network, clock and RNG.
--
-- Security:
--   * Who is acting comes from the Player object the network gives us (its UserId), never from the payload.
--   * Every payload is shape-checked (CombatValidation) and then rule-checked by the battle (Battle.submit).
--   * A per-player rate limit drops floods before any of that work, for everyone, in battle or not.
--   * Private hands go only to their owner. Refusals go only to the requester.
--   * P12: joining a battle mid-way (walking into its circle) is decided here and in Battle: the caller only reports
--     where a player stands. One battle or waiting seat per player; capacity, phase and eligibility are checked on
--     the server; a player waiting to join gets no reward if the battle ends first. Spectators (players nearby)
--     get the public snapshots and presentation, never a hand, and without teammates' chosen spells.

local Battle = require("./Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local CombatValidation = require("@game/ReplicatedStorage/Shared/CombatValidation")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")

type Battle = Battle.Battle

-- A Roblox Player in the game; a plain table with the same fields in tests.
export type PlayerRef = { UserId: number, DisplayName: string }

export type Net = {
	-- Send `payload` on the RemoteEvent named `remote` (a CombatTypes.Remotes value) to one player.
	fire: (player: PlayerRef, remote: string, payload: any) -> (),
}

export type Config = {
	net: Net,
	clock: () -> number,
	rng: (min: number, max: number) -> number,
	makeRules: () -> Battle.Rules,
	enemy: { id: string, displayName: string },
	requestLimit: number?, -- requests per player per requestWindow seconds, before any checks
	requestWindow: number?,
	battleOptions: { [string]: any }?, -- passed through to Battle.new (planningSeconds, ...), mainly for tests
	-- T20: what each player brings from their profile, read when the battle starts (and kept for rematches).
	loadoutFor: ((player: PlayerRef) -> Battle.Loadout?)?,
	-- T20: a fight ended. Called once per connected player per fight (a rematch is a new fight). Players who left
	-- get nothing. `enemyKind` is the encounter id (or `enemyKind` below for the configured enemy), for rewards and quests.
	onFinished: ((player: PlayerRef, won: boolean, enemyKind: string, battleId: string) -> ())?,
	enemyKind: string?,
	-- G42: whether a new battle is ordered by initiative (the development flag); nil or a nil result: the global switch.
	initiative: (() -> boolean?)?,
	finiteDeck: (() -> boolean?)?, -- P15: the same for finite decks
	wand: (() -> boolean?)?, -- P17: the same for the wand
}

-- P12: `pending`: walked in and waiting for the next round (participantId is "" until they are in).
type Seat = { battle: Battle, participantId: string, player: PlayerRef?, connected: boolean, pending: boolean? }
type Spectator = { battle: Battle, player: PlayerRef }

export type Hub = {
	config: Config,
	battles: { Battle },
	seats: { [number]: Seat }, -- by UserId
	requestTimes: { [number]: { number } },
	counter: number,
	circles: { [string]: Battle }, -- P12: the battle in each dueling circle
	spectators: { [number]: Spectator }, -- P12: by UserId
	joinRefused: { [number]: { battle: Battle, reason: string } }, -- P12: told once, until they walk out or it changes
	cooldown: { [number]: number }, -- P12: no walking into a battle before this time (just left one)
}

local BattleHub = {}

BattleHub.DefaultRequestLimit = 10
BattleHub.DefaultRequestWindow = 2

function BattleHub.new(config: Config): Hub
	return {
		config = config,
		battles = {},
		seats = {},
		requestTimes = {},
		counter = 0,
		circles = {},
		spectators = {},
		joinRefused = {},
		cooldown = {},
	}
end

local function seatsOf(hub: Hub, battle: Battle): { Seat }
	local result = {}
	for _, seat in hub.seats do
		if seat.battle == battle then
			table.insert(result, seat)
		end
	end
	return result
end

-- P12: what a spectator may see of a snapshot: no player's chosen spell.
local function spectatorCopy(snapshot: any): any
	local copy = table.clone(snapshot)
	copy.spectating = true
	local participants = {}
	for i, p in snapshot.participants do
		if p.plan then
			p = table.clone(p)
			p.plan = nil
		end
		participants[i] = p
	end
	copy.participants = participants
	return copy
end

-- P12: a waiting joiner becomes a participant at the start of a round: from then on their seat has its id.
local function settle(hub: Hub, battle: Battle)
	for _, seat in seatsOf(hub, battle) do
		local player = seat.player
		if seat.pending and player then
			for _, p in battle.order do
				if p.kind == "Player" and p.userId == player.UserId then
					seat.pending = false
					seat.participantId = p.id
				end
			end
		end
	end
end

local function sendToBattle(hub: Hub, battle: Battle, remote: string, payload: any)
	settle(hub, battle)
	for _, seat in seatsOf(hub, battle) do
		if seat.connected and seat.player then
			hub.config.net.fire(seat.player, remote, payload)
		end
	end
	-- P12: and to everyone watching it.
	local copy = nil
	for _, watcher in hub.spectators do
		if watcher.battle == battle then
			if not copy then
				if remote == CombatTypes.Remotes.Snapshot then
					copy = spectatorCopy(payload)
				else
					local batch = table.clone(payload)
					batch.spectating = true
					copy = batch
				end
			end
			hub.config.net.fire(watcher.player, remote, copy)
		end
	end
end

local function reject(hub: Hub, player: PlayerRef, battleId: string?, reason: CombatTypes.RejectReason)
	hub.config.net.fire(player, CombatTypes.Remotes.Rejected, {
		protocolVersion = CombatTypes.ProtocolVersion,
		battleId = battleId,
		reason = reason,
	})
end

-- True if this player is in a battle that hasn't been cleaned up (P12: or holding a seal to join one).
function BattleHub.isBusy(hub: Hub, player: PlayerRef): boolean
	return hub.seats[player.UserId] ~= nil
end

-- P12: the battle in a dueling circle, if any.
function BattleHub.battleIn(hub: Hub, circleId: string): Battle?
	return hub.circles[circleId]
end

-- P12: a player is watching `battle` (nil: none). Sends them where it stands now, or a closing copy of the one
-- they stopped watching. Players in a battle (or waiting to join one) don't spectate.
function BattleHub.setSpectating(hub: Hub, player: PlayerRef, battle: Battle?)
	local current = hub.spectators[player.UserId]
	if battle and hub.seats[player.UserId] then
		battle = nil
	end
	if (current and current.battle) == battle then
		return
	end
	if current then
		hub.spectators[player.UserId] = nil
		local closing = spectatorCopy(Battle.snapshot(current.battle))
		closing.phase = "Cleanup"
		hub.config.net.fire(player, CombatTypes.Remotes.Snapshot, closing)
	end
	if battle and battle.phase ~= "Cleanup" then
		hub.spectators[player.UserId] = { battle = battle, player = player }
		hub.config.net.fire(player, CombatTypes.Remotes.Snapshot, spectatorCopy(Battle.snapshot(battle)))
	end
end

-- P12: how long after leaving a battle a player can't walk into another (so standing in a circle when a fight ends
-- doesn't drop them straight into the next one there).
BattleHub.JoinCooldown = 8

-- P12: a player walked into a circle with a battle in it. They hold the lowest free players' seal and join at the
-- start of the next round. Returns the seal, or nil and why not: Busy (in or joining a battle), Cooldown, NoBattle,
-- Closed (the guided battle), Over, Full, AlreadyIn.
function BattleHub.tryJoin(hub: Hub, player: PlayerRef, circleId: string): (number?, string?)
	local battle = hub.circles[circleId]
	if not battle then
		return nil, "NoBattle"
	elseif hub.seats[player.UserId] then
		return nil, "Busy"
	elseif (hub.cooldown[player.UserId] or -math.huge) > hub.config.clock() then
		return nil, "Cooldown"
	end
	local slot, why = Battle.queueJoin(battle, {
		id = "",
		userId = player.UserId,
		displayName = player.DisplayName,
		loadout = if hub.config.loadoutFor then hub.config.loadoutFor(player) else nil,
	})
	if not slot then
		return nil, why
	end
	BattleHub.setSpectating(hub, player, nil)
	hub.seats[player.UserId] =
		{ battle = battle, participantId = "", player = player, connected = true, pending = true }
	hub.config.net.fire(player, CombatTypes.Remotes.Snapshot, Battle.snapshot(battle))
	return slot, nil
end

-- The enemies for an encounter (BattleRules.Encounters), ids E1..En in arena slot order. Repeated kinds are
-- numbered ("Thornling 1", "Thornling 2") so players can tell them apart. Returns the enemies and the kind that
-- rewards and quests see (the encounter id).
function BattleHub.encounterEnemies(encounterId: string, playerCount: number?): ({ Battle.EnemySpec }?, string?)
	local encounter = BattleRules.Encounters[encounterId]
	if not encounter then
		return nil, nil
	end
	local kinds = table.clone(encounter.Enemies)
	for _ = 2, playerCount or 1 do
		for _, kindId in encounter.EnemiesPerExtraPlayer or {} do
			if #kinds < BattleRules.MaxEnemies then
				table.insert(kinds, kindId)
			end
		end
	end
	local counts: { [string]: number } = {}
	for _, kindId in kinds do
		counts[kindId] = (counts[kindId] or 0) + 1
	end
	local seen: { [string]: number } = {}
	local enemies = {}
	for index, kindId in kinds do
		local kind = BattleRules.Enemies[kindId]
		seen[kindId] = (seen[kindId] or 0) + 1
		local name = if counts[kindId] > 1 then `{kind.DisplayName} {seen[kindId]}` else kind.DisplayName
		table.insert(enemies, { id = `E{index}`, displayName = name, kind = kindId })
	end
	return enemies, encounter.Id
end

-- Starts a battle for these players. `encounterId` picks the enemies (BattleRules.Encounters); without it, the
-- configured single enemy. Returns the battle, or nil and why.
-- P12: `options.circleId` puts it in that dueling circle (it must be free); `options.joinable` lets players walk in.
function BattleHub.startBattle(
	hub: Hub,
	players: { PlayerRef },
	encounterId: string?,
	options: { circleId: string?, joinable: boolean? }?
): (Battle?, string?)
	if #players == 0 then
		return nil, "no players"
	end
	local circleId = options and options.circleId
	if circleId and hub.circles[circleId] then
		return nil, `circle {circleId} is in use`
	end
	for _, player in players do
		if BattleHub.isBusy(hub, player) then
			return nil, `{player.DisplayName} is already in a battle`
		end
	end

	local enemies: { Battle.EnemySpec } = { hub.config.enemy }
	local rewardKind = hub.config.enemyKind or hub.config.enemy.id
	if encounterId then
		local list, kind = BattleHub.encounterEnemies(encounterId, #players)
		if not list then
			return nil, `unknown encounter {encounterId}`
		end
		enemies, rewardKind = list, kind :: string
	end

	hub.counter += 1
	local battleId = string.format("battle-%d-%06x", hub.counter, hub.config.rng(0, 0xFFFFFF))
	local specs = {}
	for index, player in players do
		table.insert(specs, {
			id = `P{index}`,
			userId = player.UserId,
			displayName = player.DisplayName,
			loadout = if hub.config.loadoutFor then hub.config.loadoutFor(player) else nil,
		})
	end

	local encounter = encounterId and BattleRules.Encounters[encounterId]
	local fights = 0
	local battle: Battle
	local config: Battle.Config = {
		battleId = battleId,
		players = specs,
		enemies = enemies,
		rules = hub.config.makeRules(),
		initiative = if hub.config.initiative then hub.config.initiative() else nil, -- G42: the development flag
		finiteDeck = if hub.config.finiteDeck then hub.config.finiteDeck() else nil, -- P15: the development flag
		wand = if hub.config.wand then hub.config.wand() else nil, -- P17: the development flag
		circleId = circleId, -- P12
		joinable = options ~= nil and options.joinable == true,
		reinforcements = if encounter then encounter.EnemiesPerExtraPlayer else nil, -- P12: the encounter's own
		clock = hub.config.clock,
		playbackSeconds = EffectPlan.playbackSeconds, -- U23: timers wait while clients show the round
		rng = hub.config.rng,
		callbacks = {
			snapshot = function(snapshot)
				sendToBattle(hub, battle, CombatTypes.Remotes.Snapshot, snapshot)
			end,
			hand = function(participantId, hand)
				settle(hub, battle) -- P12
				for _, seat in seatsOf(hub, battle) do
					if seat.participantId == participantId and seat.connected and seat.player then
						hub.config.net.fire(seat.player, CombatTypes.Remotes.PrivateHand, hand)
					end
				end
			end,
			presentation = function(batch)
				sendToBattle(hub, battle, CombatTypes.Remotes.Presentation, batch)
			end,
			finished = function(outcome)
				local onFinished = hub.config.onFinished
				if not onFinished then
					return
				end
				fights += 1
				local fightId = `{battleId}#{fights}`
				for _, seat in seatsOf(hub, battle) do
					local player = seat.player
					if seat.connected and player and not seat.pending then -- P12: never a waiting joiner
						onFinished(player, outcome == "Victory", rewardKind, fightId)
					end
				end
			end,
			joinsDropped = function(dropped) -- P12: the battle ended before they joined: they go back to exploring
				for _, join in dropped do
					local userId = join.spec.userId
					local seat = userId and hub.seats[userId]
					if seat and seat.battle == battle and seat.pending then
						hub.seats[userId :: number] = nil
						hub.cooldown[userId :: number] = hub.config.clock() + BattleHub.JoinCooldown
						local player = seat.player
						if player then
							local closing = Battle.snapshot(battle)
							closing.phase = "Cleanup"
							hub.config.net.fire(player, CombatTypes.Remotes.Snapshot, closing)
						end
					end
				end
			end,
			cleanup = function()
				-- Final snapshot (phase Cleanup) tells clients to close the battle screen, then free the seats.
				sendToBattle(hub, battle, CombatTypes.Remotes.Snapshot, Battle.snapshot(battle))
				for userId, seat in hub.seats do
					if seat.battle == battle then
						hub.seats[userId] = nil
						hub.cooldown[userId] = hub.config.clock() + BattleHub.JoinCooldown -- P12
					end
				end
				for userId, watcher in hub.spectators do -- P12: they saw the Cleanup copy above
					if watcher.battle == battle then
						hub.spectators[userId] = nil
					end
				end
				for id, inCircle in hub.circles do
					if inCircle == battle then
						hub.circles[id] = nil
					end
				end
				local index = table.find(hub.battles, battle)
				if index then
					table.remove(hub.battles, index)
				end
			end,
		},
	}
	for key, value in hub.config.battleOptions or {} do
		(config :: any)[key] = value
	end
	battle = Battle.new(config)

	for index, player in players do
		hub.seats[player.UserId] = { battle = battle, participantId = `P{index}`, player = player, connected = true }
	end
	table.insert(hub.battles, battle)
	if circleId then
		hub.circles[circleId] = battle
	end
	for _, player in players do
		BattleHub.setSpectating(hub, player, nil) -- P12: fighting now, not watching
	end
	Battle.start(battle)
	return battle, nil
end

-- A Combat_Request from a client. `payload` is whatever the client sent: never trusted.
function BattleHub.onRequest(hub: Hub, player: PlayerRef, payload: unknown)
	local now = hub.config.clock()
	local times = hub.requestTimes[player.UserId]
	if not times then
		times = {}
		hub.requestTimes[player.UserId] = times
	end
	local window = hub.config.requestWindow or BattleHub.DefaultRequestWindow
	while #times > 0 and now - times[1] >= window do
		table.remove(times, 1)
	end
	if #times >= (hub.config.requestLimit or BattleHub.DefaultRequestLimit) then
		return -- flood: drop silently, don't even answer
	end
	table.insert(times, now)

	local request, shapeReason = CombatValidation.validateClientRequest(payload)
	if not request then
		reject(hub, player, nil, shapeReason :: CombatTypes.RejectReason)
		return
	end
	local seat = hub.seats[player.UserId]
	if not seat or seat.pending then -- P12: a waiting joiner can't act until they are in
		reject(hub, player, request.battleId, "NotInBattle")
		return
	end
	local battle = seat.battle
	if request.kind == "Leave" then
		if request.battleId ~= battle.id then
			reject(hub, player, request.battleId, "WrongBattle")
			return
		elseif battle.phase ~= "Finished" then
			reject(hub, player, request.battleId, "WrongPhase")
			return
		end
		-- Free the seat first, so nothing more from this battle (a rematch starting for the others) reaches the
		-- leaver. Their last snapshot says Cleanup: the HUD closes and ArenaView puts the character back.
		hub.seats[player.UserId] = nil
		hub.cooldown[player.UserId] = hub.config.clock() + BattleHub.JoinCooldown -- P12
		local closing = Battle.snapshot(battle)
		closing.phase = "Cleanup"
		hub.config.net.fire(player, CombatTypes.Remotes.Snapshot, closing)
	end
	local reason = Battle.submit(battle, seat.participantId, request)
	if reason then
		reject(hub, player, request.battleId, reason)
	end
end

-- Player left the server. Their seat is kept so they can rejoin the same battle.
function BattleHub.onPlayerRemoving(hub: Hub, player: PlayerRef)
	hub.requestTimes[player.UserId] = nil
	hub.spectators[player.UserId] = nil -- P12
	hub.joinRefused[player.UserId] = nil
	local seat = hub.seats[player.UserId]
	if seat and seat.pending then
		-- P12: left while waiting to join: the seal is free again; they were never in it.
		hub.seats[player.UserId] = nil
		Battle.cancelJoin(seat.battle, player.UserId)
		return
	end
	if seat then
		seat.connected = false
		seat.player = nil
		Battle.setConnected(seat.battle, seat.participantId, false)
	end
end

-- Player joined (or rejoined) the server. If their battle is still running, put them back in it.
function BattleHub.onPlayerAdded(hub: Hub, player: PlayerRef)
	local seat = hub.seats[player.UserId]
	if seat then
		seat.player = player
		seat.connected = true
		Battle.setConnected(seat.battle, seat.participantId, true)
	end
end

-- Call every heartbeat.
function BattleHub.tick(hub: Hub)
	for _, battle in table.clone(hub.battles) do
		Battle.tick(battle)
	end
end

-- End every battle (server shutting down).
function BattleHub.shutdown(hub: Hub)
	for _, battle in table.clone(hub.battles) do
		Battle.destroy(battle)
	end
end

return table.freeze(BattleHub)
