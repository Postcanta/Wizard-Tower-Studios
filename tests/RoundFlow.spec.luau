--!strict
-- T30: round-flow regression. Plays whole seeded battles through the real server (Battle + CombatRules, with
-- EffectPlan playback times) and feeds every message, at the moment it was sent, into a client BattleState that
-- runs on a simulated clock. Checks what the player would see:
--   * each round's effects add up: when a held snapshot is applied, the health and shield the client built from the
--     landed events equal the server's numbers (no missing or extra events);
--   * cards stay locked while a round plays, and unlock once it has been shown;
--   * nobody loses two turns in a row to freezes;
--   * every planning deadline leaves the full planning time after the round has been shown;
--   * the battle ends with a banner only after the final blow has been shown.
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local BattleState = require("../src/client/UI/BattleState")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

local STEP = 0.05 -- client frame, seconds
local PLANNING = 30
local checked = 0 -- rounds whose events were compared with the server
local revives = 0 -- G44: revives seen across every run (Phoenix Rite is in the every-spell deck)

-- One of every spell, so every effect (heals, freezes, boosts, weakens, shields, burns) turns up.
local everySpell: { [string]: number } = {}
for _, spell in SpellConfig.All do
	everySpell[spell.id] = 1
end

local function seededRng(seed: number): (number, number) -> number
	local state = seed % 2147483646 + 1
	return function(min: number, max: number): number
		state = (state * 48271) % 2147483647
		return min + state % (max - min + 1)
	end
end

type Message = { at: number, kind: string, payload: any }

-- A player who picks a random affordable card and a random fitting target, or passes.
-- G44: fallen teammates a revive could bring back (reported, still here, not revived before).
local function fallen(battle: any, p: any): { any }
	local result = {}
	for _, other in battle.order do
		if other ~= p and other.team == p.team and other.defeated and not other.revived and other.connected then
			table.insert(result, other)
		end
	end
	return result
end

local function randomRequest(battle: any, p: any, rng: (number, number) -> number): any
	local options = {}
	for _, card in p.hand do
		local spell = SpellConfig.ById[card.spellId]
		if spell.cost <= p.energy and (spell.targeting ~= "FallenAlly" or #fallen(battle, p) > 0) then
			table.insert(options, card)
		end
	end
	if #options == 0 or rng(1, 5) == 1 then
		return { kind = "Pass", battleId = battle.id, round = battle.round }
	end
	local card = options[rng(1, #options)]
	for _, option in options do
		if SpellConfig.ById[option.spellId].targeting == "FallenAlly" then
			card = option -- G44: always bring a teammate back when it can, so revives get checked too
		end
	end
	local spell = SpellConfig.ById[card.spellId]
	local ally = spell.targeting == "SingleAlly" or spell.targeting == "AllAllies"
	local pool = if spell.targeting == "FallenAlly"
		then fallen(battle, p)
		else Battle.living(battle, if ally then "Players" else "Enemies")
	local target = pool[rng(1, #pool)]
	return { kind = "Cast", battleId = battle.id, round = battle.round, cardId = card.cardId, targetId = target.id }
end

local function shieldOf(p: any): number
	local total = 0
	for _, status in p.statuses do
		if status.kind == "Shield" then
			total += status.amount
		end
	end
	return total
end

local function playOne(T: any, seed: number, playerCount: number, encounterId: string?)
	local rng = seededRng(seed)
	local now = 1000
	local inbox: { Message } = {}
	local function push(kind: string)
		return function(a: any, b: any)
			table.insert(inbox, { at = now, kind = kind, payload = if kind == "Hand" then { a, b } else a })
		end
	end
	local players = {}
	for i = 1, playerCount do
		table.insert(players, { id = `P{i}`, displayName = `Bot {i}`, loadout = { deck = everySpell } })
	end
	local battle = Battle.new({
		battleId = `flow{seed}`,
		players = players,
		enemies = if encounterId
			then BattleHub.encounterEnemies(encounterId, playerCount) :: any
			else { { id = "E1", displayName = "Hollow Sentinel" } },
		rules = CombatRules.new(),
		callbacks = { snapshot = push("Snapshot"), hand = push("Hand"), presentation = push("Presentation") } :: any,
		clock = function()
			return now
		end,
		rng = rng,
		planningSeconds = PLANNING,
		playbackSeconds = EffectPlan.playbackSeconds,
	})
	Battle.start(battle)

	local state = BattleState.new()
	local t = now
	local delivered = 0
	local frozenRounds: { [string]: number } = {}
	local label = `seed {seed}, {playerCount}p, {encounterId or "sentinel"}`
	for _ = 1, 200000 do
		-- Deliver what the server has sent by now, in order (P1's view: other players' hands aren't sent to it).
		while inbox[delivered + 1] and inbox[delivered + 1].at <= t do
			delivered += 1
			local m = inbox[delivered]
			if m.kind == "Snapshot" then
				BattleState.applySnapshot(state, m.payload, t)
			elseif m.kind == "Hand" then
				if m.payload[1] == "P1" then
					BattleState.applyHand(state, m.payload[2], t)
				end
			else
				local before = state.playbackEnd
				local wait = BattleState.applyPresentation(state, m.payload, t)
				T.truthy(math.abs(t + wait - math.max(t, before)) < 1e-6, `{label}: batch starts after the last one`)
				for _, event in m.payload.events do
					if event.kind == "Revived" then
						revives += 1
					end
					if event.kind == "StatusTick" and event.status == "Freeze" then
						local last = frozenRounds[event.targetId]
						T.truthy(
							last == nil or m.payload.round > last + 1,
							`{label}: {event.targetId} frozen two rounds in a row`
						)
						frozenRounds[event.targetId] = m.payload.round
					end
				end
			end
		end
		-- The moment a held snapshot applies, what the client built from the events must match it.
		local pending = state.pendingSnapshot
		if pending and t >= state.playbackEnd then
			checked += 1
			local shown = BattleState.shownSnapshot(state, t) :: any
			for i, p in pending.participants do
				local mine = shown.participants[i]
				T.equal(mine.health, p.health, `{label}: round {pending.round} {p.id} health from the events`)
				T.equal(shieldOf(mine), shieldOf(p), `{label}: round {pending.round} {p.id} shield from the events`)
			end
		end
		BattleState.advance(state, t)
		local view = BattleState.view(state, t)
		if #state.playing > 0 then
			T.truthy(view.cardsLocked, `{label}: cards locked while the round plays`)
		end
		local shown = state.snapshot
		local caughtUp = not state.pendingSnapshot and #state.playing == 0 and delivered == #inbox
		if caughtUp and battle.phase == "Finished" then
			T.truthy(view.banner ~= nil, `{label}: banner once the final blow has been shown`)
			return
		end
		if caughtUp and shown and shown.phase == "Planning" and battle.phase == "Planning" then
			-- Everyone has seen the round: the timer must still have the full planning time left.
			T.truthy(
				(battle.deadline :: number) - t >= PLANNING - 0.2,
				`{label}: round {battle.round} timer ran while effects played`
			)
			now = t
			for _, p in battle.order do
				if battle.phase == "Planning" and p.kind == "Player" and p.health > 0 and #p.actions == 0 then
					local reason = Battle.submit(battle, p.id, randomRequest(battle, p, rng))
					T.equal(reason, nil, `{label}: request refused`)
				end
			end
		end
		t += STEP
		now = math.max(now, t)
	end
	error(`{label}: battle never finished`)
end

return function(T)
	T.test("T30: rounds flow from server to screen: effects add up, timers wait, freezes don't chain", function()
		for seed = 1, 16 do -- P3: 16 (not 12) so a two-player run still sees a revive with 25 spells
			playOne(T, seed, 1 + seed % 2, if seed % 3 == 0 then "thornling_thicket" else nil)
		end
		for seed = 17, 22 do -- P11: three and four players
			playOne(T, seed, 3 + seed % 2, if seed % 3 == 0 then "thornling_thicket" else nil)
		end
		T.truthy(checked >= 50, `compared {checked} rounds`)
		T.truthy(revives >= 1, `saw {revives} revives`)
	end)
end
