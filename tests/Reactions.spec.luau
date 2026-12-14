--!strict
-- P10p: reactions end to end: the shared rules (ReactionRules) against the server's battles, the registry's categories,
-- what the snapshot tells the HUD, and that every preview the HUD shows is what then happens.
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleState = require("../src/client/UI/BattleState")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local ReactionConfig = require("@game/ReplicatedStorage/Shared/Spells/ReactionConfig")
local ReactionHints = require("../src/client/UI/ReactionHints")
local ReactionRules = require("@game/ReplicatedStorage/Shared/Spells/ReactionRules")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SpellDetails = require("@game/ReplicatedStorage/Shared/Spells/SpellDetails")
local StatusChips = require("../src/client/UI/StatusChips")
local TelegraphArt = require("@game/ReplicatedStorage/Shared/Art/TelegraphArt")

type Participant = Battle.Participant

-- Rolls always give the minimum; card ids still come out unique.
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

type Harness = { battle: Battle.Battle, batches: { any }, now: number }

local function start(players: number, enemies: { any }?): Harness
	local h: Harness = { batches = {}, now = 0 } :: any
	local list = {}
	for i = 1, players do
		table.insert(list, { id = `P{i}`, displayName = `P{i}` })
	end
	local noop = function() end
	h.battle = Battle.new({
		battleId = "b1",
		players = list,
		enemies = enemies or { { id = "E1", displayName = "Sentinel" } },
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

-- Enemies do nothing this round (they planned when it started).
local function quiet(h: Harness)
	for _, p in h.battle.order do
		if p.kind == "Enemy" then
			p.energy = 0
			table.clear(p.hand)
			table.clear(p.deck)
			table.clear(p.discard)
			table.clear(p.actions)
		end
	end
end

local function give(h: Harness, id: string, spellId: string): string
	local p = get(h, id)
	p.energy = 10
	p.hand[1] = { cardId = `c-{id}-{spellId}-{h.battle.round}`, spellId = spellId }
	return p.hand[1].cardId
end

-- One round: each listed player casts (in the order given), every other living player passes. Returns the round's
-- resolve events.
local function round(h: Harness, casts: { { string } }): { any }
	local acted = {}
	for _, c in casts do
		local id, spellId, targetId = c[1], c[2], c[3]
		local cardId = give(h, id, spellId)
		h.now += 1
		local err = Battle.submit(
			h.battle,
			id,
			{ kind = "Cast", battleId = "b1", round = h.battle.round, cardId = cardId, targetId = targetId }
		)
		assert(err == nil, `{id} {spellId}: {tostring(err)}`)
		acted[id] = true
	end
	for _, p in h.battle.order do
		if p.kind == "Player" and p.health > 0 and not acted[p.id] and #p.actions == 0 then
			h.now += 1
			Battle.submit(h.battle, p.id, { kind = "Pass", battleId = "b1", round = h.battle.round })
		end
	end
	for i = #h.batches, 1, -1 do
		local first = h.batches[i].events[1]
		if first.kind == "PhaseChanged" and first.phase == "Resolve" then
			return h.batches[i].events
		end
	end
	error("no resolve batch")
end

local function reactions(events: { any }): { any }
	local out = {}
	for _, e in events do
		if e.kind == "Reaction" then
			table.insert(out, e)
		end
	end
	return out
end

local function damageFrom(events: { any }, reaction: string, targetId: string): number
	for _, e in events do
		if e.kind == "Damage" and e.reaction == reaction and e.targetId == targetId then
			return e.amount + e.absorbed
		end
	end
	return -1
end

local function ids(list: { any }, field: string): string
	local out = {}
	for _, item in list do
		table.insert(out, tostring(item[field]))
	end
	return table.concat(out, ",")
end

-- The hint the HUD would give `myId` for `spellId` at `targetId` now.
local function hint(h: Harness, myId: string, spellId: string, targetId: string?, id: string): ReactionHints.Hint?
	local spell = SpellConfig.get(spellId) :: SpellConfig.Spell
	for _, x in ReactionHints.forSpell(Battle.snapshot(h.battle), myId, spell, targetId) do
		if x.id == id then
			return x
		end
	end
	return nil
end

local function previewAmount(h: Harness, myId: string, spellId: string, targetId: string, id: string): number?
	local snapshot = Battle.snapshot(h.battle)
	local fighters = ReactionHints.fighters(snapshot)
	local spell = SpellConfig.get(spellId) :: SpellConfig.Spell
	for _, p in ReactionRules.preview(fighters[myId], spell, fighters[targetId], snapshot.round, 0) do
		if p.id == id then
			return p.amount
		end
	end
	return nil
end

return function(T)
	T.test("P10p: the registry says what the rules do: categories, enemies, setups", function()
		local enemy: ReactionRules.Fighter = {
			id = "E1",
			kind = "Enemy",
			health = 1,
			burns = {},
			shield = 0,
			momentum = 0,
		}
		local player = table.clone(enemy)
		player.id, player.kind = "P1", "Player"
		for _, entry in ReactionConfig.All do
			local trigger: SpellConfig.Spell? = nil
			for _, spell in SpellConfig.All do
				if not trigger and ReactionRules.Triggers[entry.id](spell) then
					trigger = spell
				end
			end
			assert(trigger, entry.id)
			T.equal(ReactionRules.canSetOff(entry.id, enemy, trigger), entry.enemies, `{entry.id}: enemies flag`)
			T.truthy(ReactionRules.canSetOff(entry.id, player, trigger), `{entry.id}: players set it off`)
			T.truthy(string.find(ReactionConfig.sentence(entry), "percent", 1, true) == nil, `{entry.id}: number in`)
			T.truthy(entry.needs ~= "" and entry.uses ~= "" and entry.lasts ~= "", entry.id)
		end
		T.equal(ReactionConfig.ById.ThermalShatter.category, "Elemental", "the one a caster can do alone")
		local enemies = {}
		for _, entry in ReactionConfig.All do
			if entry.enemies then
				table.insert(enemies, entry.id)
			end
		end
		T.equal(table.concat(enemies, ","), "ThermalShatter,Overcharge", "the reactions enemies can set off")
		T.equal(#SpellDetails.reactionGuide(), #ReactionConfig.All, "the spellbook explains every one")
	end)

	T.test("P10p: rounding: every reaction rounds down, shields stop at the cap", function()
		local caster: ReactionRules.Fighter =
			{ id = "P2", kind = "Player", health = 700, burns = {}, shield = 0, momentum = 0 }
		local target: ReactionRules.Fighter = {
			id = "E1",
			kind = "Enemy",
			health = 500,
			burns = { { damagePerTurn = 45, turnsLeft = 2, casterId = "P1" } },
			shield = 0,
			momentum = 0,
		}
		local lance = SpellConfig.get("glacier_frost_lance") :: SpellConfig.Spell
		T.equal(ReactionRules.shatter(caster, lance, target), 112, "90 x 125% = 112.5")
		T.equal(ReactionRules.overchargeBurst(45), 67, "45 x 150% = 67.5")
		T.equal(ReactionRules.fanned(31), 46, "31 x 150% = 46.5")
		T.equal(ReactionRules.arc(141), 56, "141 x 40% = 56.4")
		T.equal(ReactionRules.bastionShield(250, 182), 300, "250 + 72, capped")
		T.equal(ReactionRules.bastionShield(100, 182), 172, "182 x 40% = 72.8")
		target.health = 0
		T.equal(ReactionRules.shatter(caster, lance, target), nil, "nothing on a fallen target")
	end)

	T.test(
		"P10p: four players in seat order: fan, overcharge, then shatter the same burn, each as previewed",
		function()
			local h = start(4)
			quiet(h)
			round(h, { { "P1", "ember_kindle", "E1" } })
			quiet(h)
			local e1 = get(h, "E1")
			local burn = e1.burns[1]
			local d, turns = burn.damagePerTurn, burn.turnsLeft
			-- What the HUD shows P2 (Wind Blade) before anyone acts.
			T.equal(
				previewAmount(h, "P2", "zephyr_wind_blade", "E1", "Wildfire"),
				(ReactionRules.fanned(d) - d) * turns
			)
			local events = round(h, {
				{ "P2", "zephyr_wind_blade", "E1" },
				{ "P3", "tempest_chain_surge", "E1" },
				{ "P4", "glacier_frost_lance", "E1" },
			})
			local list = reactions(events)
			T.equal(
				ids(list, "reaction"),
				"Wildfire,Overcharge,ThermalShatter",
				"in seat order, each on what the last left"
			)
			T.equal(ids(list, "sourceId"), "P2,P3,P4")
			T.equal(ids(list, "category"), "TeamUp,TeamUp,TeamUp")
			for _, e in list do
				T.equal(table.concat(e.partners, ","), "P1", `{e.reaction}: set up by P1's Kindle`)
			end
			local fanned = ReactionRules.fanned(d)
			T.equal(
				damageFrom(events, "Overcharge", "E1"),
				ReactionRules.overchargeBurst(fanned),
				"one fanned tick x 150%"
			)
			T.equal(
				damageFrom(events, "ThermalShatter", "E1"),
				math.floor(fanned * (turns - 1) * ReactionConfig.ById.ThermalShatter.percent / 100),
				"what Overcharge left (a turn less) x 125%"
			)
			T.equal(#e1.burns, 0, "the shatter ended the burn")
		end
	)

	T.test("P10p: the other way round, the shatter goes first and leaves nothing for the rest", function()
		local h = start(4)
		quiet(h)
		round(h, { { "P4", "ember_kindle", "E1" } })
		quiet(h)
		local list = reactions(round(h, {
			{ "P1", "glacier_frost_lance", "E1" },
			{ "P2", "tempest_chain_surge", "E1" },
			{ "P3", "zephyr_wind_blade", "E1" },
		}))
		T.equal(ids(list, "reaction"), "ThermalShatter", "the burns are gone before the others act")
	end)

	T.test(
		"P10p: stacked: one Chain Surge sets off Stormguard, Overcharge and Thunderstorm; one Bloom two more",
		function()
			local h = start(4, { { id = "E1", displayName = "A" }, { id = "E2", displayName = "B" } })
			quiet(h)
			round(h, {
				{ "P1", "ember_kindle", "E1" },
				{ "P2", "glacier_crystal_barrier", "P4" },
				{ "P3", "zephyr_headwind", "E1" },
			})
			quiet(h)
			local before = get(h, "E2").health
			local events = round(h, { { "P4", "tempest_chain_surge", "E1" } })
			local list = reactions(events)
			T.equal(ids(list, "reaction"), "Stormguard,Overcharge,Thunderstorm")
			local partners = {}
			for _, e in list do
				table.insert(partners, table.concat(e.partners, "+"))
			end
			T.equal(table.concat(partners, ","), "P2,P1,P3", "each names its own setter")
			local hit = 0
			for _, e in events do
				if e.kind == "Damage" and e.spellId == "tempest_chain_surge" and e.targetId == "E1" then
					hit = e.amount + e.absorbed
				end
			end
			T.equal(before - get(h, "E2").health, ReactionRules.arc(hit), "the arc is 40% of the hit, rounded down")

			-- A Zephyr with Momentum and a teammate's ice shield, healed by Verdant: Second Wind, then Living Bastion on
			-- the bigger heal.
			local g = start(3)
			quiet(g)
			round(g, { { "P1", "zephyr_wind_blade", "E1" }, { "P2", "glacier_crystal_barrier", "P1" } })
			quiet(g)
			local p1 = get(g, "P1")
			p1.health = 100
			local shield = p1.shield
			local preview = previewAmount(g, "P3", "verdant_bloom", "P1", "LivingBastion")
			local heal = ReactionRules.scaled(140, ReactionConfig.ById.SecondWind.percent)
			local events2 = round(g, { { "P3", "verdant_bloom", "P1" } })
			T.equal(ids(reactions(events2), "reaction"), "SecondWind,LivingBastion")
			T.equal(p1.shield, ReactionRules.bastionShield(shield, heal), "40% of the heal Second Wind made bigger")
			T.equal(preview, p1.shield - shield, "as the preview said")
		end
	)

	T.test("P10p: cross-school decks and solo elementals: spell schools count, not players'", function()
		-- A Tempest player who learned Kindle sets up Overcharge for another Tempest player.
		local h = start(2)
		quiet(h)
		round(h, { { "P1", "ember_kindle", "E1" } })
		quiet(h)
		local list = reactions(round(h, { { "P2", "tempest_chain_surge", "E1" } }))
		T.equal(ids(list, "reaction"), "Overcharge")
		-- One player alone: their own burn never Overcharges, but their own frost shatters it (Elemental).
		local s = start(1)
		quiet(s)
		round(s, { { "P1", "ember_kindle", "E1" } })
		quiet(s)
		T.equal(#reactions(round(s, { { "P1", "tempest_chain_surge", "E1" } })), 0, "no Overcharge on your own burn")
		quiet(s)
		T.equal(hint(s, "P1", "glacier_frost_lance", "E1", "ThermalShatter") ~= nil, true, "the HUD says it's ready")
		local solo = reactions(round(s, { { "P1", "glacier_frost_lance", "E1" } }))
		T.equal(ids(solo, "reaction"), "ThermalShatter")
		T.equal(solo[1].category, "Solo", "an elemental from your own setup")
		T.equal(#solo[1].partners, 0)
		T.equal((TelegraphArt.reaction("ThermalShatter", "Solo") :: any).text, "Elemental! Thermal Shatter")
	end)

	T.test("P10p: enemy reactions: one Thornling's lightning Overcharges another's thorns, as the HUD warns", function()
		local h = start(1, {
			{ id = "E1", displayName = "Thornling", kind = "thornling" },
			{ id = "E2", displayName = "Thornling", kind = "thornling" },
		})
		quiet(h)
		local e1, e2 = get(h, "E1"), get(h, "E2")
		e1.energy = 10
		e1.hand = { { cardId = "t", spellId = "enemy_smoldering_thorns" } }
		e1.actions = { { kind = "Cast", battleId = "b1", round = 1, cardId = "t", targetId = "P1" } }
		round(h, {})
		local p1 = get(h, "P1")
		T.truthy(#p1.burns > 0 and p1.burns[1].casterId == "E1", "burning from the first Thornling")
		quiet(h)
		e2.energy = 10
		e2.hand = { { cardId = "s", spellId = "enemy_static_strike" } }
		e2.actions = { { kind = "Cast", battleId = "b1", round = h.battle.round, cardId = "s", targetId = "P1" } }
		local threats = ReactionHints.enemyThreats(Battle.snapshot(h.battle), "P1")
		local warned = threats.P1 and threats.P1[1]
		T.truthy(warned and warned.id == "Overcharge" and warned.category == "Enemy", "the HUD warns of it")
		local expected = ReactionRules.overchargeBurst(p1.burns[1].damagePerTurn)
		local events = round(h, {})
		local list = reactions(events)
		T.equal(ids(list, "reaction"), "Overcharge")
		T.equal(list[1].category, "Enemy")
		T.equal(table.concat(list[1].partners, ","), "E1")
		T.equal(damageFrom(events, "Overcharge", "P1"), expected)
		local callout = TelegraphArt.reaction("Overcharge", "Enemy") :: any
		T.equal(callout.text, "Enemy reaction! Overcharge")
		T.equal(callout.style, "Enemy")
	end)

	T.test("P10p: shield provenance: only a shield a teammate's Glacier spell added to last counts", function()
		local h = start(3)
		quiet(h)
		round(h, { { "P2", "glacier_crystal_barrier", "P1" } })
		local shieldRow
		for _, p in Battle.snapshot(h.battle).participants do
			if p.id == "P1" then
				for _, s in p.statuses do
					shieldRow = if s.kind == "Shield" then s else shieldRow
				end
			end
		end
		T.truthy(shieldRow and shieldRow.sourceId == "P2" and shieldRow.school == "Glacier", "the snapshot says whose")
		quiet(h)
		T.truthy(hint(h, "P1", "tempest_chain_surge", "E1", "Stormguard") ~= nil, "Stormguard ready")
		-- A Verdant shield added on top takes it over: no Stormguard.
		round(h, { { "P3", "verdant_life_bond", "P1" } })
		quiet(h)
		T.equal(get(h, "P1").shieldSchool, "Verdant")
		T.equal(hint(h, "P1", "tempest_chain_surge", "E1", "Stormguard"), nil, "the HUD drops it")
		T.equal(#reactions(round(h, { { "P1", "tempest_chain_surge", "E1" } })), 0, "and so does the battle")
		-- Your own Glacier shield never counts; a broken shield forgets whose it was.
		local s = start(1)
		quiet(s)
		round(s, { { "P1", "glacier_crystal_barrier", "P1" } })
		quiet(s)
		T.equal(#reactions(round(s, { { "P1", "tempest_chain_surge", "E1" } })), 0, "your own ice")
		local p = get(s, "P1")
		CombatRules.applyDamage(p, p.shield + 1)
		T.equal(p.shieldCasterId, nil)
		T.equal(p.shieldSchool, nil)
	end)

	T.test("P10p: teammates' chosen spells: shared with the party, and what they line up", function()
		local h = start(2)
		quiet(h)
		local cardId = give(h, "P1", "ember_kindle")
		h.now += 1
		T.equal(
			Battle.submit(
				h.battle,
				"P1",
				{ kind = "Cast", battleId = "b1", round = 1, cardId = cardId, targetId = "E1" }
			),
			nil
		)
		local snapshot = Battle.snapshot(h.battle)
		local p1, p2 = snapshot.participants[1], snapshot.participants[2]
		T.truthy(p1.plan and p1.plan.spellId == "ember_kindle" and p1.plan.targetId == "E1", "P1's choice is shown")
		T.equal(p2.plan, nil, "nothing for a player still choosing")
		T.equal((snapshot :: any).hand, nil, "hands stay private")
		local maybe = hint(h, "P2", "tempest_chain_surge", "E1", "Overcharge")
		T.truthy(maybe and maybe.status == "Potential", "P2 sees an Overcharge that depends on P1 going first")
		T.truthy(maybe and string.find(maybe.line, "P1's Kindle lands first", 1, true) ~= nil, maybe and maybe.line)
		T.equal(ReactionHints.planText(snapshot, "P2", p1), "Kindle at Sentinel")
		local helps = ReactionHints.planHelps(snapshot, "P2", p1, { SpellConfig.get("tempest_chain_surge") :: any })
		T.truthy(table.find(helps, "Sets up Overcharge for your Chain Surge") ~= nil, table.concat(helps, "|"))
		-- In seat order the potential one goes off.
		local list = reactions(round(h, { { "P2", "tempest_chain_surge", "E1" } }))
		T.equal(ids(list, "reaction"), "Overcharge")
		-- Seen from P1, P2's later plan sets up nothing this round.
		local g = start(2)
		quiet(g)
		local c2 = give(g, "P2", "ember_kindle")
		g.now += 1
		Battle.submit(g.battle, "P2", { kind = "Cast", battleId = "b1", round = 1, cardId = c2, targetId = "E1" })
		T.equal(hint(g, "P1", "tempest_chain_surge", "E1", "Overcharge"), nil, "P2 acts after P1")
	end)

	T.test("P10p: initiative: a quick shield from a later seat still sets up Stormguard in the same round", function()
		for _, on in { false, true } do
			local h = start(2)
			h.battle.initiative = on
			quiet(h)
			local cardId = give(h, "P2", "glacier_crystal_barrier")
			h.now += 1
			Battle.submit(
				h.battle,
				"P2",
				{ kind = "Cast", battleId = "b1", round = 1, cardId = cardId, targetId = "P1" }
			)
			local maybe = hint(h, "P1", "tempest_chain_surge", "E1", "Stormguard")
			if on then
				T.truthy(maybe and maybe.status == "Potential", "initiative: possible, by turn order")
				T.truthy(maybe and string.find(maybe.line, "goes first", 1, true) ~= nil, maybe and maybe.line)
			else
				T.equal(maybe, nil, "player-first: P2 acts after P1, so not this round")
			end
			local list = reactions(round(h, { { "P1", "tempest_chain_surge", "E1" } }))
			T.equal(
				ids(list, "reaction"),
				if on then "Stormguard" else "",
				if on then "quick shield first" else "seat order"
			)
		end
	end)

	T.test("P10p: the HUD: a ready card glows, its target row previews the reaction, the log names its kind", function()
		local h = start(1)
		quiet(h)
		round(h, { { "P1", "ember_kindle", "E1" } })
		quiet(h)
		local lance = give(h, "P1", "glacier_frost_lance")
		local p1 = get(h, "P1")
		local state = BattleState.new()
		BattleState.applySnapshot(state, Battle.snapshot(h.battle), 0)
		local cards = {}
		for _, card in p1.hand do
			table.insert(cards, { cardId = card.cardId, spellId = card.spellId, energyCost = 1, playable = true })
		end
		BattleState.applyHand(
			state,
			{
				protocolVersion = 1,
				seq = 1,
				battleId = "b1",
				participantId = "P1",
				round = h.battle.round,
				cards = cards,
			} :: any,
			0
		)
		local view = BattleState.view(state, 0)
		local glowing
		for _, card in view.cards do
			if card.cardId == lance then
				glowing = card.reaction
			end
		end
		T.truthy(glowing and glowing.status == "Ready" and glowing.names == "Thermal Shatter", "the card is ready")
		BattleState.tapCard(state, lance, 0)
		view = BattleState.view(state, 0)
		local row = view.enemies[1]
		local amount = previewAmount(h, "P1", "glacier_frost_lance", "E1", "ThermalShatter")
		T.equal(row.reaction, `Thermal Shatter +{amount}`, "the target row previews it")
		T.equal(row.reactionStatus, "Ready")
		T.equal(StatusChips.forRow(row)[1].key, "Reaction", "first on the row")
		T.truthy(string.find(row.reactionLines[1], "ends every burn", 1, true) ~= nil, "and says it uses the burns")
		local line = BattleState.describe(
			state,
			{
				kind = "Reaction",
				reaction = "Overcharge",
				sourceId = "E1",
				targetId = "P1",
				category = "Enemy",
				partners = {},
			} :: any
		)
		T.equal(line, "Enemy reaction! Overcharge from Sentinel: lightning flares through your flames")
	end)
end
