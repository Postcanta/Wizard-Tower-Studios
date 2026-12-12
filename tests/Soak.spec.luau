--!strict
-- P10a: the combat server under a long random load. Seeded battles of every encounter with 1 to 4 players on random
-- decks, gear and levels, initiative on or off, fed a mix of good plays, passes, stale or someone else's requests,
-- garbage payloads, disconnects and rejoins, rematches and leaves. After every step: nothing errors, the numbers stay
-- in range, each private hand reaches only its owner, every player's snapshots arrive in order, and battles finish
-- and free their seats. The same seed always plays the same battles.
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

local Remotes = CombatTypes.Remotes

local BATTLES = 160
local MAX_STEPS = 900

-- A small seeded generator (Park-Miller), so runs repeat exactly.
local function generator(seed: number)
	local state = seed % 2147483647
	local self = {}
	function self.float(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	function self.int(min: number, max: number): number
		return min + math.floor(self.float() * (max - min + 1))
	end
	function self.pick<T>(list: { T }): T
		return list[self.int(1, #list)]
	end
	return self
end

local PLAYER_SPELLS: { string } = {}
for _, spell in SpellConfig.All do
	if string.sub(spell.id, 1, 6) ~= "enemy_" then
		table.insert(PLAYER_SPELLS, spell.id)
	end
end
table.sort(PLAYER_SPELLS)
local ENCOUNTERS: { string } = {}
for id in BattleRules.Encounters do
	table.insert(ENCOUNTERS, id)
end
table.sort(ENCOUNTERS)

local GARBAGE: { any } = {
	"cast",
	42,
	true,
	{},
	{ kind = "Cast" },
	{ kind = "Explode", battleId = "x" },
	{ kind = "Cast", battleId = "x", round = 0 / 0, cardId = "c", targetId = "E1" },
	{ kind = "Cast", battleId = "x", round = 1, cardId = string.rep("c", 500), targetId = "E1" },
	{ kind = "Pass", battleId = "x", round = 1, extra = 1 },
	{ kind = "Pass", battleId = { "x" }, round = 1 },
	{ kind = "Rematch", battleId = "" },
	{ [1] = "Pass" },
}

type Stats = {
	battles: number,
	finished: number,
	victories: number,
	rounds: number,
	requests: number,
	rejected: number,
	casts: number,
	problems: { string },
}

local function runBattle(seed: number, stats: Stats)
	local rng = generator(seed)
	local now = 1000
	local sent: { { userId: number, remote: string, payload: any } } = {}
	local hub = BattleHub.new({
		net = {
			fire = function(p, remote, payload)
				table.insert(sent, { userId = p.UserId, remote = remote, payload = payload })
			end,
		},
		clock = function()
			return now
		end,
		rng = function(min: number, max: number): number
			return rng.int(min, max)
		end,
		makeRules = CombatRules.new,
		enemy = { id = "E1", displayName = "Hollow Sentinel" },
		initiative = function(): boolean?
			return seed % 3 == 0
		end,
		loadoutFor = function(_player)
			if rng.float() < 0.2 then
				return nil -- the prototype deck
			end
			local deck: { [string]: number } = {}
			for _ = 1, rng.int(3, 8) do
				deck[rng.pick(PLAYER_SPELLS)] = rng.int(1, 3)
			end
			return {
				deck = deck,
				bonusHealth = rng.int(0, 400),
				bonusPower = rng.int(0, 30),
				bonusEnergy = rng.int(0, 2),
			}
		end,
	})
	-- P11: from the seed (was rng.int(1, 4), whose first draw is always tiny here, so every soak battle was solo).
	local count = 1 + seed % BattleRules.MaxPlayers
	local players: { BattleHub.PlayerRef } = {}
	for i = 1, count do
		table.insert(players, { UserId = seed * 10 + i, DisplayName = `P{i}` })
	end
	local encounter = rng.pick(ENCOUNTERS)
	local battle = BattleHub.startBattle(hub, players, encounter) :: any
	stats.battles += 1
	local owner: { [number]: string } = {} -- userId -> participant id
	for i, p in players do
		owner[p.UserId] = `P{i}`
	end
	local online: { [number]: boolean } = {}
	for _, p in players do
		online[p.UserId] = true
	end
	local lastSeq: { [number]: number } = {}
	local checked = 0
	local function problem(text: string)
		if #stats.problems < 20 then
			table.insert(stats.problems, `seed {seed} ({encounter}, {count}p, round {battle.round}): {text}`)
		end
	end

	local function check()
		for _, p in battle.byId do
			if p.health < 0 or p.health > p.maxHealth then
				problem(`{p.id} health {p.health}/{p.maxHealth}`)
			end
			if p.energy < 0 or (p.kind == "Player" and p.energy > BattleRules.Energy.Max) then
				problem(`{p.id} energy {p.energy}`)
			end
			if (p.shield or 0) < 0 then
				problem(`{p.id} shield {p.shield}`)
			end
			if p.kind == "Player" and #p.hand > BattleRules.Player.HandSize then
				problem(`{p.id} holds {#p.hand} cards`)
			end
		end
		for i = checked + 1, #sent do
			local s = sent[i]
			if s.remote == Remotes.PrivateHand and s.payload.participantId ~= owner[s.userId] then
				problem(`{s.payload.participantId}'s hand went to {owner[s.userId]}`)
			elseif s.remote == Remotes.Snapshot and s.payload.battleId == battle.id then
				local last = lastSeq[s.userId]
				if last and s.payload.seq < last then
					problem(`snapshot {s.payload.seq} after {last} for {owner[s.userId]}`)
				end
				lastSeq[s.userId] = s.payload.seq
			elseif s.remote == Remotes.Rejected then
				stats.rejected += 1
			end
		end
		checked = #sent
	end

	local function request(p: BattleHub.PlayerRef, payload: any)
		stats.requests += 1
		local ok, err = pcall(BattleHub.onRequest, hub, p, payload)
		if not ok then
			problem(`request error: {err}`)
		end
	end

	local finishedOnce = false
	for _ = 1, MAX_STEPS do
		if not table.find(hub.battles, battle) then
			break
		end
		local who = rng.pick(players)
		local me = battle.byId[owner[who.UserId]]
		local roll = rng.float()
		if not online[who.UserId] then
			if roll < 0.3 then
				online[who.UserId] = true
				BattleHub.onPlayerAdded(hub, who)
			end
		elseif battle.phase == "Planning" then
			if roll < 0.62 and me and #me.hand > 0 then
				local card = rng.pick(me.hand)
				local ids = {}
				for id in battle.byId do
					table.insert(ids, id)
				end
				table.sort(ids)
				stats.casts += 1
				request(who, {
					kind = "Cast",
					battleId = battle.id,
					round = battle.round,
					cardId = card.cardId,
					targetId = rng.pick(ids),
				})
			elseif roll < 0.75 then
				request(who, { kind = "Pass", battleId = battle.id, round = battle.round })
			elseif roll < 0.83 then
				request(who, rng.pick(GARBAGE))
			elseif roll < 0.9 then
				-- Stale or borrowed: an old round, or another player's card.
				local other = battle.byId[owner[rng.pick(players).UserId]]
				local card = other and other.hand[1]
				request(who, {
					kind = "Cast",
					battleId = battle.id,
					round = if rng.float() < 0.5 then math.max(1, battle.round - 1) else battle.round,
					cardId = if card then card.cardId else "nope",
					targetId = "E1",
				})
			elseif roll < 0.93 and count > 1 then
				online[who.UserId] = false
				BattleHub.onPlayerRemoving(hub, who)
			end
		elseif battle.phase == "Finished" then
			if not finishedOnce then
				finishedOnce = true
				stats.finished += 1
				stats.rounds += battle.round
				if battle.outcome == "Victory" then
					stats.victories += 1
				end
			end
			if roll < 0.15 then
				request(who, { kind = "Rematch", battleId = battle.id })
			elseif roll < 0.3 then
				request(who, { kind = "Leave", battleId = battle.id })
			end
		end
		-- Time moves on: usually a moment, sometimes far enough for the planning timer to run out.
		now += if rng.float() < 0.08 then 60 else rng.float() * 2
		local ok, err = pcall(BattleHub.tick, hub)
		if not ok then
			problem(`tick error: {err}`)
		end
		check()
	end
	-- Whatever is still running ends when time runs out with nobody playing.
	for _ = 1, 400 do
		if not table.find(hub.battles, battle) then
			break
		end
		now += 60
		BattleHub.tick(hub)
	end
	check()
	if table.find(hub.battles, battle) then
		problem(`never ended (phase {battle.phase})`)
	end
	for _, p in players do
		if BattleHub.isBusy(hub, p) then
			problem(`{owner[p.UserId]}'s seat was never freed`)
		end
	end
end

return function(T)
	T.test(`P10a: soak: {BATTLES} random battles of every encounter keep every rule`, function()
		local stats: Stats = {
			battles = 0,
			finished = 0,
			victories = 0,
			rounds = 0,
			requests = 0,
			rejected = 0,
			casts = 0,
			problems = {},
		}
		for seed = 1, BATTLES do
			runBattle(seed * 7 + 3, stats)
		end
		for _, text in stats.problems do
			print("  soak: " .. text)
		end
		T.equal(#stats.problems, 0, "no rule broken")
		T.equal(stats.battles, BATTLES)
		T.truthy(stats.finished > BATTLES * 0.6, `most fights reach an end ({stats.finished})`)
		T.truthy(stats.victories > 0 and stats.victories < stats.finished, "some won, some lost")
		print(
			`  soak: {stats.battles} battles, {stats.finished} finished ({stats.victories} won, {string.format(
				"%.1f",
				stats.rounds / math.max(1, stats.finished)
			)} rounds avg), {stats.requests} requests ({stats.casts} casts), {stats.rejected} refused`
		)
	end)
end
