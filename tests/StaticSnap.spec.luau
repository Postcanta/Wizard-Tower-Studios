--!strict
-- P14: Static Snap, the Stormbound Colossus' telegraphed interrupt (BattleRules.Interrupt): telegraphed in Planning,
-- quick enough to come before players' ordinary spells (legacy order and initiative alike), answered by quick spells
-- and full shields, spending the fizzled spell's card and energy, on a cooldown, and never chaining.
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local EnemyAI = require("@game/ServerScriptService/Server/Gameplay/EnemyAI")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant

local SNAP = "enemy_static_snap"
local COLOSSUS = { id = "E1", displayName = "Stormbound Colossus", kind = "stormbound_colossus" }

-- Rolls give the minimum; card ids still come out unique.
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

local function start(playerCount: number, enemies: { Battle.EnemySpec }, initiative: boolean?): Harness
	local h: Harness = { batches = {}, now = 0 } :: any
	local players = {}
	for i = 1, playerCount do
		table.insert(players, { id = `P{i}`, displayName = `Player {i}` })
	end
	local noop = function() end
	h.battle = Battle.new({
		battleId = "b1",
		players = players,
		enemies = enemies,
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
		initiative = initiative,
	} :: any)
	Battle.start(h.battle)
	return h
end

local function get(h: Harness, id: string): Participant
	return Battle.participant(h.battle, id) :: Participant
end

-- The enemy will cast `spellId` at `targetId` this round (already planned and telegraphed).
local function enemyCasts(h: Harness, enemyId: string, spellId: string, targetId: string)
	local e = get(h, enemyId)
	e.energy = 10
	e.hand = { { cardId = `ec-{spellId}-{h.battle.round}`, spellId = spellId } }
	e.actions = {
		{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = e.hand[1].cardId, targetId = targetId },
	}
end

local function cast(h: Harness, id: string, spellId: string, targetId: string): string
	local p = get(h, id)
	p.energy = math.max(p.energy, SpellConfig.ById[spellId].cost)
	local cardId = `pc-{id}-{spellId}-{h.battle.round}`
	p.hand[1] = { cardId = cardId, spellId = spellId }
	h.now += 1
	local refused = Battle.submit(h.battle, id, {
		kind = "Cast",
		battleId = "b1",
		round = h.battle.round,
		cardId = cardId,
		targetId = targetId,
	})
	assert(refused == nil, refused)
	return cardId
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

local function indexOf(events: { any }, test: (any) -> boolean): number?
	for i, e in events do
		if test(e) then
			return i
		end
	end
	return nil
end

local function castBy(events: { any }, casterId: string, spellId: string): number?
	return indexOf(events, function(e)
		return e.kind == "SpellCast" and e.casterId == casterId and e.spellId == spellId
	end)
end

local function fizzleOf(events: { any }, id: string): any
	local i = indexOf(events, function(e)
		return e.kind == "StatusTick" and e.status == "Interrupt" and e.targetId == id
	end)
	return i and events[i]
end

local function appliedTo(events: { any }, id: string): any
	local i = indexOf(events, function(e)
		return e.kind == "StatusApplied" and e.status == "Interrupt" and e.targetId == id
	end)
	return i and events[i]
end

return function(T)
	T.test("P14: Static Snap is a small quick interrupt, configurable, only the Colossus has it", function()
		local snap = SpellConfig.ById[SNAP]
		T.truthy(snap and snap.school == "Tempest" and snap.cost == 1)
		T.truthy(snap.effects[1].kind == "Damage" and snap.effects[1].max <= 40, "low damage")
		T.truthy(snap.effects[2].kind == "Interrupt")
		local colossus = BattleRules.Enemies.stormbound_colossus
		T.equal((colossus.Cooldowns :: any)[SNAP], 3, "three-round cooldown")
		T.equal((colossus.Priorities :: any)[SNAP], BattleRules.Interrupt.Priority)
		T.equal(BattleRules.Initiative.Enabled, false, "initiative stays off globally")
		for id, kind in BattleRules.Enemies do
			if id ~= "stormbound_colossus" then
				T.equal(kind.Deck[SNAP], nil, `{id} doesn't snap`)
			end
		end
	end)

	T.test("P14: the Colossus plans it off cooldown on attacking rounds, and it shows during Planning", function()
		local h = start(1, { COLOSSUS })
		local e = get(h, "E1")
		local function offer(): any
			e.energy = 10
			e.hand = {
				{ cardId = `snap-{h.battle.round}`, spellId = SNAP },
				{ cardId = `strike-{h.battle.round}`, spellId = "enemy_static_strike" },
			}
			e.actions = EnemyAI.plan(h.battle, e, 1)
			return e.actions[1]
		end
		T.equal(h.battle.phase, "Planning")
		T.equal(offer().cardId, `snap-{h.battle.round}`, "round 1: snaps")
		T.equal((e.cooldowns :: any)[SNAP], h.battle.round + 3)
		local row
		for _, p in Battle.snapshot(h.battle).participants do
			if p.id == "E1" then
				row = p
			end
		end
		T.truthy(row.intents and row.intents[1].spellId == SNAP and row.intents[1].targetId == "P1", "telegraphed")
		h.battle.round = 3
		T.equal(offer().cardId, "strike-3", "round 3: still cooling down")
		h.battle.round = 4
		T.truthy(offer() == nil or offer().cardId ~= "snap-4", "round 4: guarding, no attacks")
		h.battle.round = 5
		T.equal(offer().cardId, "snap-5", "round 5: ready again")
	end)

	T.test(
		"P14: it goes before an ordinary spell, which fizzles, spends its card and energy and does nothing",
		function()
			for _, initiative in { false, true } do
				local h = start(1, { COLOSSUS }, initiative)
				local p1, e = get(h, "P1"), get(h, "E1")
				enemyCasts(h, "E1", SNAP, "P1")
				p1.energy = 3
				local cardId = cast(h, "P1", "ember_cinder_bolt", "E1")
				local events = resolveEvents(h)
				local label = if initiative then "initiative" else "legacy"
				local fizzled = fizzleOf(events, "P1")
				T.truthy(castBy(events, "E1", SNAP), label)
				T.truthy(fizzled and fizzled.spellId == "ember_cinder_bolt", `{label}: the bolt fizzles, named`)
				T.equal(castBy(events, "P1", "ember_cinder_bolt"), nil, `{label}: never cast`)
				T.equal(e.health, e.maxHealth, `{label}: no damage`)
				T.equal(
					indexOf(events, function(ev)
						return ev.kind == "Reaction"
					end),
					nil,
					`{label}: no team-up`
				)
				-- The same round with no snap leaves the same energy: the bolt was paid either way.
				local c = start(1, { COLOSSUS }, initiative)
				enemyCasts(c, "E1", "enemy_static_strike", "P1")
				get(c, "P1").energy = 3
				cast(c, "P1", "ember_cinder_bolt", "E1")
				T.equal(p1.energy, get(c, "P1").energy, `{label}: energy spent as if cast`)
				for _, card in p1.hand do
					T.truthy(card.cardId ~= cardId, `{label}: card spent`)
				end
				T.truthy(p1.health < p1.maxHealth, `{label}: the snap's small hit landed`)
			end
		end
	)

	T.test("P14: quick spells answer it: a full shield blocks it, a Thunderclap fizzles it", function()
		for _, initiative in { false, true } do
			local label = if initiative then "initiative" else "legacy"
			-- P2's Crystal Barrier on P1 lands first and soaks the whole snap: P1's bolt goes ahead.
			local h = start(2, { COLOSSUS }, initiative)
			enemyCasts(h, "E1", SNAP, "P1")
			cast(h, "P1", "ember_cinder_bolt", "E1")
			cast(h, "P2", "glacier_crystal_barrier", "P1")
			local events = resolveEvents(h)
			T.truthy(
				(castBy(events, "P2", "glacier_crystal_barrier") :: number) < (castBy(events, "E1", SNAP) :: number),
				`{label}: the shield first`
			)
			T.equal(appliedTo(events, "P1").turns, 0, `{label}: blocked by the shield`)
			T.equal(fizzleOf(events, "P1"), nil, `{label}: nothing fizzles`)
			T.truthy(castBy(events, "P1", "ember_cinder_bolt"), `{label}: the bolt goes ahead`)

			-- P2's Thunderclap on the Colossus lands first: the snap itself fizzles.
			local g = start(2, { COLOSSUS }, initiative)
			enemyCasts(g, "E1", SNAP, "P1")
			cast(g, "P1", "ember_cinder_bolt", "E1")
			cast(g, "P2", "tempest_thunderclap", "E1")
			local clap = resolveEvents(g)
			local snapFizzle = fizzleOf(clap, "E1")
			T.truthy(snapFizzle and snapFizzle.spellId == SNAP, `{label}: the snap fizzles`)
			T.truthy(castBy(clap, "P1", "ember_cinder_bolt"), `{label}: the bolt goes ahead`)
		end
		-- A shield that doesn't hold the whole hit doesn't stop it.
		local h = start(1, { COLOSSUS })
		get(h, "P1").shield = 5
		enemyCasts(h, "E1", SNAP, "P1")
		cast(h, "P1", "ember_cinder_bolt", "E1")
		T.truthy(fizzleOf(resolveEvents(h), "P1"), "a thin shield breaks and the spell still fizzles")
	end)

	T.test(
		"P14: Steady Roots (Focused) shrugs off one interrupt, in the same round or the next, then is gone",
		function()
			for _, initiative in { false, true } do
				local label = if initiative then "initiative" else "legacy"
				-- Same round: P2's Steady Roots on P1 is quick, so it lands before the snap.
				local h = start(2, { COLOSSUS }, initiative)
				enemyCasts(h, "E1", SNAP, "P1")
				cast(h, "P1", "ember_cinder_bolt", "E1")
				cast(h, "P2", "verdant_steady_roots", "P1")
				local events = resolveEvents(h)
				T.equal(appliedTo(events, "P1").turns, 0, `{label}: shrugged off`)
				T.truthy(
					indexOf(events, function(e)
						return e.kind == "StatusTick" and e.status == "Focused" and e.targetId == "P1"
					end),
					`{label}: the focus is spent`
				)
				T.truthy(castBy(events, "P1", "ember_cinder_bolt"), `{label}: the bolt goes ahead`)
				T.equal(get(h, "P1").focusedRound, nil, `{label}: gone`)
			end
			-- A round ahead: it still holds when the snap comes, and the planner won't waste a snap on a focused player.
			local h = start(1, { COLOSSUS })
			local p1 = get(h, "P1")
			get(h, "E1").actions = {}
			cast(h, "P1", "verdant_steady_roots", "P1")
			T.equal(p1.focusedRound, 2, "holds through round 2")
			local snapshotRow
			for _, p in Battle.snapshot(h.battle).participants do
				if p.id == "P1" then
					snapshotRow = p
				end
			end
			local shown = false
			for _, status in snapshotRow.statuses do
				shown = shown or status.kind == "Focused"
			end
			T.truthy(shown, "Focused shows on the row")
			local e = get(h, "E1")
			e.energy = 10
			e.hand = { { cardId = "snap-x", spellId = SNAP }, { cardId = "strike-x", spellId = "enemy_static_strike" } }
			-- (the planner's check on an attacking round: round 2 is the Colossus' guard)
			h.battle.round, p1.focusedRound = 3, 3
			local plan = EnemyAI.plan(h.battle, e, 1)
			T.equal(plan[1].cardId, "strike-x", "no snap at a focused player")
			h.battle.round, p1.focusedRound = 2, 2
			enemyCasts(h, "E1", SNAP, "P1")
			cast(h, "P1", "ember_cinder_bolt", "E1")
			local events = resolveEvents(h)
			T.equal(fizzleOf(events, "P1"), nil, "round 2: still focused")
			T.truthy(castBy(events, "P1", "ember_cinder_bolt"))
		end
	)

	T.test("P14: ordinary damage never interrupts, and the legacy order is unchanged without a snap", function()
		local h = start(1, { COLOSSUS })
		enemyCasts(h, "E1", "enemy_static_strike", "P1")
		cast(h, "P1", "ember_cinder_bolt", "E1")
		local events = resolveEvents(h)
		T.truthy(
			(castBy(events, "P1", "ember_cinder_bolt") :: number)
				< castBy(events, "E1", "enemy_static_strike") :: number
		)
		T.equal(get(h, "P1").interruptRound, nil)
		T.equal(fizzleOf(events, "P1"), nil)
	end)

	T.test(
		"P14: solo and 4v4 against the Colossus: snaps come, never twice in 3 rounds, never on the same player twice in a row",
		function()
			for _, size in { 1, 4 } do
				local enemies = { COLOSSUS }
				if size == 4 then
					for i = 2, 4 do
						table.insert(enemies, { id = `E{i}`, displayName = "Thornling", kind = "thornling" })
					end
				end
				local h = start(size, enemies)
				local snaps: { number } = {}
				local lastFizzle: { [string]: number } = {}
				for _ = 1, 24 do
					if h.battle.phase ~= "Planning" then
						break
					end
					local round = h.battle.round
					for i = 1, size do
						local p = get(h, `P{i}`)
						if p.health > 0 then
							cast(h, `P{i}`, "ember_cinder_bolt", "E1")
						end
					end
					if h.battle.round == round then
						h.now += 1000
						Battle.tick(h.battle)
					end
					local events = resolveEvents(h)
					if castBy(events, "E1", SNAP) then
						table.insert(snaps, round)
					end
					for i = 1, size do
						local id = `P{i}`
						if fizzleOf(events, id) then
							T.truthy(lastFizzle[id] ~= round - 1, `{size}p: P{i} fizzled two rounds running`)
							lastFizzle[id] = round
						end
					end
				end
				T.truthy(#snaps > 0, `{size}p: the Colossus snapped`)
				for i = 2, #snaps do
					T.truthy(snaps[i] - snaps[i - 1] >= 3, `{size}p: snaps {snaps[i - 1]} and {snaps[i]}`)
				end
			end
		end
	)
end
