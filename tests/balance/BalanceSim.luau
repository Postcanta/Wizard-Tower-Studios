--!strict
-- Balance simulator: plays whole battles through the real engine (Battle, T10 + CombatRules, G10) with simple
-- bot players, and reports win rates, battle length, damage per energy and health left. Use it after changing
-- SpellConfig or BattleRules. Results depend only on the seed (G30: reproducible baselines, see docs/BALANCE.md).
-- Bot players, each turn, cast the card worth most now:
--   * shields and heals when they (or an ally) are below half health, on the most hurt ally;
--   * otherwise damage (spells that hit every enemy count once per enemy), plus the value of a freeze on an enemy
--     that isn't frozen, a boost (Stoke) when they have damage cards to follow it, or a weaken (Static Hex) on an
--     enemy that isn't weakened;
--   * pass to save energy when a much stronger spell that hits every enemy is one round away.

local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local EnemyAI = require("@game/ServerScriptService/Server/Gameplay/EnemyAI")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local SpellSpeed = require("@game/ReplicatedStorage/Shared/Spells/SpellSpeed")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant
export type Deck = { [string]: number }

export type Stats = {
	battles: number,
	wins: number,
	winRate: number,
	averageRounds: number,
	shortest: number,
	longest: number,
	timeouts: number, -- lost because the round limit ran out (P15: finite decks: the safety backstop)
	-- P15 (finite decks): battles in which a player ran out of cards, battles lost for that, team-ups and player
	-- spells fizzled (cards lost) per battle.
	exhausted: number,
	outOfSpells: number,
	teamUps: number,
	fizzles: number,
	-- P16: casts of each player spell (all battles), energy players spent on spells that deal damage and on the rest,
	-- and the longest battle's rounds are `longest` above.
	casts: { [string]: number },
	attackEnergy: number,
	supportEnergy: number,
	damagePerEnergy: number, -- G30: damage dealt to enemies (burns included) per energy the players spent
	healthLeft: number, -- G30: in won battles, the party's health left as a share of its maximum
}

-- Park-Miller generator so results depend only on the seed.
local function seededRng(seed: number): (number, number) -> number
	local state = seed % 2147483646 + 1
	return function(min: number, max: number): number
		state = (state * 48271) % 2147483647
		return min + state % (max - min + 1)
	end
end

local SHIELD_FIRST = 1e6 -- a shield or heal's value when someone is hurt starts here, above any damage
local ENEMY_TURN = 100 -- G30: what an enemy's lost turn (freeze) or a weakened hit is worth, in damage

-- P16: switches the bots read (BalanceSim.p16): ignoreSnaps: they don't read telegraphed interrupts.
local P16 = { ignoreSnaps = false, wandOnly = false } -- P17: wandOnly: the bot only ever uses the wand

local function effectOf(spell: SpellConfig.Spell, kind: string): any
	for _, effect in spell.effects do
		if effect.kind == kind then
			return effect
		end
	end
	return nil
end

local function botRequest(battle: Battle, p: Participant): any
	local foes = Battle.living(battle, "Enemies")
	local allies = Battle.living(battle, "Players")
	-- The most hurt ally below half health with no shield (shields and heals go there).
	local hurt: Participant? = nil
	for _, ally in allies do
		if ally.health < ally.maxHealth / 2 and ally.shield == 0 and (not hurt or ally.health < hurt.health) then
			hurt = ally
		end
	end
	local target = foes[1]
	local bestDamage = 0
	for _, card in p.hand do
		bestDamage = math.max(bestDamage, EnemyAI.averageDamage(SpellConfig.ById[card.spellId]))
	end
	-- G44: a fallen teammate who can still be brought back (first in turn order).
	local fallen: Participant? = nil
	for _, other in battle.order do
		if not fallen and other ~= p and other.team == p.team and other.defeated and not other.revived then
			fallen = other
		end
	end
	-- P5: the ally a Life Bond would protect: the hurt one if that isn't the bot, else the first other ally.
	local partner: Participant? = if hurt and hurt ~= p then hurt else nil
	for _, ally in allies do
		if not partner and ally ~= p then
			partner = ally
		end
	end
	-- P9: what a cleanse would take off an ally: the burn damage still to come and its weakness (as lost damage).
	local function afflictions(ally: Participant): number
		local total = 0
		for _, burn in ally.burns do
			total += burn.damagePerTurn * burn.turnsLeft
		end
		return total + bestDamage * ally.weakness / 100
	end
	local sick: Participant? = nil -- the ally a single-target cleanse would help most
	for _, ally in allies do
		if afflictions(ally) > 0 and (not sick or afflictions(ally) > afflictions(sick)) then
			sick = ally
		end
	end
	-- P5: Vitality charges (P6: Momentum for Zephyr) make an empowered spell this much bigger.
	local function boost(spell: SpellConfig.Spell): number
		local charges = if spell.school == "Zephyr" then p.momentum else p.vitality
		return if spell.empower then 1 + spell.empower * charges / 100 else 1
	end
	-- P6: a ward goes where the enemies' telegraphs say a single-target hit is coming (the biggest one), like a
	-- player reading the HUD.
	local incoming: { [Participant]: number } = {}
	local snapped: Participant? = nil -- P14: an ally an enemy interrupt is aimed at this round
	local readSnaps = not P16.ignoreSnaps -- P16
	for _, foe in foes do
		for _, action in foe.actions do
			if action.kind == "Cast" then
				for _, card in foe.hand do
					local s = SpellConfig.ById[card.spellId]
					if card.cardId == action.cardId and s.targeting == "SingleEnemy" and not s.charge then
						local aimed = Battle.participant(battle, action.targetId)
						if aimed then
							incoming[aimed] = (incoming[aimed] or 0) + EnemyAI.averageDamage(s)
							local focused = aimed.focusedRound and aimed.focusedRound >= battle.round
							if readSnaps and effectOf(s, "Interrupt") and not focused then
								snapped = aimed
							end
						end
					end
				end
			end
		end
	end
	-- Not an ally a teammate is already warding this round.
	for _, ally in allies do
		for _, action in ally.actions do
			if action.kind == "Cast" then
				for _, card in ally.hand do
					local s = SpellConfig.ById[card.spellId]
					if card.cardId == action.cardId and (effectOf(s, "Evade") or effectOf(s, "Deflect")) then
						local covered = Battle.participant(battle, action.targetId)
						if covered then
							incoming[covered] = nil
						end
					end
				end
			end
		end
	end
	local wardee: Participant = p
	local threat = 0
	-- P10p: in seat order (a table keyed by participants iterates in memory order, so ties went a different way
	-- each run and Zephyr rows never repeated exactly).
	for _, ally in allies do
		local amount = incoming[ally] or 0
		local ready = (ally.evadeRound or 0) >= battle.round
			or (ally.deflectRound or 0) >= battle.round
			or (ally.wardRestRound or 0) >= battle.round -- resting: a ward would be shrugged off
		if not ready and amount > threat then
			wardee, threat = ally, amount
		end
	end
	local function value(spell: SpellConfig.Spell): number
		if spell.targeting == "FallenAlly" then
			return if fallen then SHIELD_FIRST * 2 else 0 -- G44: a teammate back beats anything else
		end
		if spell.targeting == "SingleAlly" or spell.targeting == "AllAllies" then
			local bond = effectOf(spell, "Bond")
			if bond and partner then
				-- P5: a shield plus half of what the partner would take while bonded; not twice on the same ally.
				if partner.bond and partner.bond.untilRound >= battle.round then
					return 0
				end
				local worth = 80 + ENEMY_TURN * bond.percent / 100 * (bond.rounds + 1) * 0.5
				return (if hurt == partner then SHIELD_FIRST else 0) + worth / spell.cost
			end
			if effectOf(spell, "Cleanse") then
				-- P9: what it removes, plus its heal or shield if someone is hurt, or its boost.
				local removed = 0
				for _, ally in (if spell.targeting == "AllAllies" then allies else { sick }) :: { Participant } do
					removed += afflictions(ally)
				end
				local extra = 0
				for _, effect in spell.effects do
					if effect.kind == "Heal" or effect.kind == "Shield" then
						extra += if hurt then effect.amount else 0
					elseif effect.kind == "Charm" then
						extra += bestDamage * effect.percent / 100 * 0.8 * #allies
					end
				end
				if removed > 0 then
					return (removed + extra) / spell.cost
				end -- nothing to cleanse: valued like any shield, heal or boost below
			end
			if effectOf(spell, "Focus") then
				-- P14: Steady Roots on the ally a telegraphed interrupt is aimed at (no one else's spell already on it).
				local covered = false
				for _, ally in allies do
					for _, action in ally.actions do
						if action.kind == "Cast" and action.targetId == (snapped and snapped.id) then
							for _, card in ally.hand do
								local s = SpellConfig.ById[card.spellId]
								covered = covered or (card.cardId == action.cardId and effectOf(s, "Focus") ~= nil)
							end
						end
					end
				end
				return if snapped and not covered then SHIELD_FIRST + ENEMY_TURN / spell.cost else 0
			end
			if effectOf(spell, "Evade") or effectOf(spell, "Deflect") then
				-- P6: one enemy hit taken away (enemies pick other targets in a team, so it is worth less there);
				-- a deflected hit also lands on an enemy.
				-- The telegraphed hit it takes away (and, deflected, lands on an enemy). First if that ally is hurt.
				if threat <= 0 then
					return 0
				end
				local worth = threat + (if effectOf(spell, "Deflect") then threat * 0.8 else 0)
				-- Like a shield: only when the ally it covers is hurt, and only against a big hit (not a pack's).
				if wardee ~= hurt or threat < ENEMY_TURN then
					return 0
				end
				return SHIELD_FIRST + worth / spell.cost
			end
			local charge = effectOf(spell, "Energy")
			if charge then
				-- G39: worth it when a card in hand costs more than it has; about 60 damage per energy, a bit later.
				local wants = false
				for _, card in p.hand do
					wants = wants or SpellConfig.ById[card.spellId].cost > p.energy
				end
				return if wants and not hurt then (charge.amount - spell.cost) * 60 * 0.8 else 0
			end
			local charm = effectOf(spell, "Charm")
			if charm then
				-- Boost: worth part of the next damage spell, if not already boosted and not needed for healing.
				return if p.charm == 0 and not hurt then bestDamage * charm.percent / 100 * 0.8 else 0
			end
			-- G37: a taunt goes on the bot itself, so it is only worth it to cover a hurt ally (or itself, alone).
			if not hurt or (effectOf(spell, "Taunt") and hurt == p and #allies > 1) then
				return 0
			end
			if effectOf(spell, "Regen") and (hurt :: Participant).regen then
				return 0 -- G41: already healing; another would only replace it
			end
			local amount = 0
			for _, effect in spell.effects do
				if effect.kind == "Heal" then
					amount += effect.amount * boost(spell) -- P5: Vitality
				elseif effect.kind == "Shield" then
					amount += effect.amount
				elseif effect.kind == "Reflect" then
					amount += effect.amount * 0.6 -- G38: usually not all of it gets sent back
				elseif effect.kind == "Regen" then
					amount += effect.healPerTurn * effect.turns * 0.7 -- G41: slower, and some may land on full health
				end
			end
			return SHIELD_FIRST + amount * (if spell.targeting == "AllAllies" then #allies else 1) / spell.cost
		end
		local damage = EnemyAI.averageDamage(spell) * boost(spell) -- P5: Vitality
		local total = if spell.targeting == "AllEnemies" then damage * #foes else damage
		if effectOf(spell, "Interrupt") and not CombatRules.resting(target, battle.round) then
			total += ENEMY_TURN -- G43: its next spell this round fizzles
		end
		if effectOf(spell, "Freeze") and not (target.frozenRound and target.frozenRound >= battle.round) then
			total += ENEMY_TURN
		end
		if effectOf(spell, "Dispel") then
			total += target.shield + (if target.charm > 0 then ENEMY_TURN * target.charm / 100 else 0) -- G35
		end
		local weaken = effectOf(spell, "Weaken")
		if weaken and target.weakness == 0 then
			total += ENEMY_TURN * weaken.percent / 100
		end
		local hit = effectOf(spell, "Damage")
		if hit and hit.afflictedBonus and CombatRules.afflicted(battle, target) then
			total += damage * hit.afflictedBonus / 100 -- P3: Chain Surge on a set-up target
		end
		local trap = effectOf(spell, "Trap")
		if trap then
			-- G36: part of the next hit (often an ally's); P3: Conductive Mark charges every enemy
			for _, foe in (if spell.targeting == "AllEnemies" then foes else { target }) do
				if foe.mark < trap.percent then
					total += bestDamage * (trap.percent - foe.mark) / 100 * 0.8
				end
			end
		end
		return total
	end
	local best, bestValue = nil, 0
	local saveFor = 0 -- the best all-enemy card that is one round of energy away
	for _, card in p.hand do
		local spell = SpellConfig.ById[card.spellId]
		local v = value(spell)
		if spell.cost <= p.energy then
			if v > bestValue then
				best, bestValue = card, v
			end
		elseif spell.targeting == "AllEnemies" and spell.cost <= p.energy + BattleRules.Energy.PerRound then
			saveFor = math.max(saveFor, v)
		end
	end
	-- P15: with finite decks a hand of cards the bot sees no use for never cycles (nothing reshuffles it away): when
	-- the hand is full or the deck is empty, it casts the cheapest card it can rather than pass.
	if not best and Battle.finiteDeckOn(battle) and (#p.deck == 0 or #p.hand >= BattleRules.Player.HandSize) then
		local cheapest = math.huge
		for _, card in p.hand do
			local s = SpellConfig.ById[card.spellId]
			if s.cost <= p.energy and s.cost < cheapest and (s.targeting ~= "FallenAlly" or fallen) then
				best, cheapest = card, s.cost
			end
		end
		if best then
			bestValue = SHIELD_FIRST
		end
	end
	-- P17: the wand, when the battle has it: instead of passing (or always, for the wandOnly exploit test).
	local wand = Battle.wandOn(battle) and target ~= nil
	if wand and P16.wandOnly then
		best = nil
	end
	-- Like a player: skip a weak card this round to afford a spell that hits every enemy next round.
	if not best or (bestValue < SHIELD_FIRST and saveFor > bestValue * 1.6) then
		if wand and snapped ~= p then
			local id = BattleRules.Wand.CardId
			return { kind = "Cast", battleId = battle.id, round = battle.round, cardId = id, targetId = target.id }
		end
		return { kind = "Pass", battleId = battle.id, round = battle.round }
	end
	local spell = SpellConfig.ById[best.spellId]
	-- P14: a telegraphed interrupt at this bot: a spell that isn't quick would only fizzle (spending its card and
	-- energy), so it holds its energy instead, like a player reading the warning.
	if snapped == p and SpellSpeed.of(spell) <= 0 then
		return { kind = "Pass", battleId = battle.id, round = battle.round }
	end
	local ally = spell.targeting == "SingleAlly" or spell.targeting == "AllAllies"
	local toHurt = hurt
		and not effectOf(spell, "Charm")
		and not effectOf(spell, "Taunt")
		and not effectOf(spell, "Energy") -- G37, G39: on itself
		and not (effectOf(spell, "Bond") and partner) -- P5: on the partner
	local targetId = if spell.targeting == "FallenAlly" and fallen
		then fallen.id -- G44
		elseif effectOf(spell, "Bond") and partner then partner.id -- P5
		elseif effectOf(spell, "Cleanse") and sick then sick.id -- P9
		elseif effectOf(spell, "Focus") and snapped then snapped.id -- P14
		elseif effectOf(spell, "Evade") or effectOf(spell, "Deflect") then wardee.id -- P6
		elseif ally then (if toHurt then (hurt :: Participant).id else p.id)
		else target.id
	return { kind = "Cast", battleId = battle.id, round = battle.round, cardId = best.cardId, targetId = targetId }
end

type Result = {
	won: boolean,
	rounds: number,
	timedOut: boolean,
	damage: number,
	energy: number,
	healthLeft: number,
	exhausted: boolean, -- P15
	outOfSpells: boolean,
	teamUps: number,
	fizzles: number,
	casts: { [string]: number }, -- P16
	attackEnergy: number,
	supportEnergy: number,
}

local BalanceSim = {}
-- G42: true plays every battle in initiative order (BattleRules.Initiative); nil: the global switch.
BalanceSim.initiative = nil :: boolean?
-- P15: true plays every battle with finite decks (BattleRules.FiniteDeck); nil: the global switch.
BalanceSim.finiteDeck = nil :: boolean?
BalanceSim.wand = nil :: boolean? -- P17
-- P16: bot switches (ignoreSnaps: they cast into telegraphed interrupts, like new players, to measure fizzles).
BalanceSim.p16 = P16
-- P16: players after the first walk in at the start of this round (P12 joining, with the encounter's reinforcements).
BalanceSim.joinAt = nil :: number?

local function playOne(
	decks: { Deck | false },
	rng: (number, number) -> number,
	encounterId: string?,
	level: number?
): Result
	local now = 0
	local players = {}
	for i, deck in decks do
		local growth = level or 1 -- G26: level growth, as ProgressHub.loadout gives it (no equipment)
		table.insert(players, {
			id = `P{i}`,
			displayName = `Bot {i}`,
			loadout = {
				deck = if deck then deck else nil,
				bonusHealth = ProgressionConfig.levelHealth(growth),
				bonusEnergy = ProgressionConfig.levelEnergy(growth),
			},
		})
	end
	local damage, energy = 0, 0
	local teamUps, fizzles, reason = 0, 0, nil
	local casts, attackEnergy, supportEnergy = {}, 0, 0
	local function presentation(batch: any)
		for _, event in batch.events do
			if event.kind == "Reaction" and event.category == "TeamUp" then
				teamUps += 1
			elseif
				event.kind == "StatusTick"
				and event.status == "Interrupt"
				and string.sub(event.targetId, 1, 1) == "P"
			then
				fizzles += 1
			elseif event.kind == "BattleEnded" then
				reason = event.reason
			end
			if event.kind == "Damage" and string.sub(event.targetId, 1, 1) == "E" then
				damage += event.amount + event.absorbed
			elseif event.kind == "SpellCast" and string.sub(event.casterId, 1, 1) == "P" then
				local spell = SpellConfig.ById[event.spellId]
				energy += spell.cost
				casts[spell.id] = (casts[spell.id] or 0) + 1 -- P16
				if effectOf(spell, "Damage") then
					attackEnergy += spell.cost
				else
					supportEnergy += spell.cost
				end
			end
		end
	end
	local noop = function() end
	-- P16: with joinAt, only the first player starts; the others walk in.
	local joiners = {}
	if BalanceSim.joinAt and #players > 1 then
		joiners = { table.unpack(players, 2) }
		players = { players[1] }
	end
	local encounter = encounterId and BattleRules.Encounters[encounterId]
	local battle = Battle.new({
		battleId = "sim",
		players = players,
		enemies = if encounterId
			then BattleHub.encounterEnemies(encounterId, #players) :: any
			else { { id = "E1", displayName = "Hollow Sentinel" } },
		joinable = #joiners > 0,
		reinforcements = if encounter then (encounter :: any).EnemiesPerExtraPlayer else nil,
		rules = CombatRules.new(),
		callbacks = { snapshot = noop, hand = noop, presentation = presentation } :: any,
		clock = function()
			return now
		end,
		rng = rng,
		initiative = BalanceSim.initiative, -- G42
		finiteDeck = BalanceSim.finiteDeck, -- P15
		wand = BalanceSim.wand, -- P17
	})
	Battle.start(battle)
	local exhausted = false
	while battle.phase == "Planning" do
		if #joiners > 0 and battle.round >= (BalanceSim.joinAt :: number) - 1 then
			for i, spec in joiners do
				spec.userId = 100 + i
				Battle.queueJoin(battle, spec :: any) -- in at the next round's start
			end
			joiners = {}
		end
		local acted = false
		for _, p in battle.order do
			exhausted = exhausted or Battle.exhausted(battle, p)
			if battle.phase == "Planning" and p.kind == "Player" and p.health > 0 and #p.actions == 0 then
				-- P15: alone, a revive card can never be cast: throw it away so the hand can draw.
				if Battle.finiteDeckOn(battle) and #decks == 1 then
					for i = #p.hand, 1, -1 do
						if SpellConfig.ById[p.hand[i].spellId].targeting == "FallenAlly" then
							now += 1
							local refused = Battle.submit(battle, p.id, {
								kind = "Discard",
								battleId = battle.id,
								round = battle.round,
								cardId = p.hand[i].cardId,
							})
							assert(refused == nil, `bot discard refused: {refused}`)
						end
					end
				end
				if #p.actions > 0 or battle.phase ~= "Planning" then
					continue -- discarding the last card: out of cards, passed on their own
				end
				now += 1
				acted = true
				local refused = Battle.submit(battle, p.id, botRequest(battle, p))
				assert(refused == nil, `bot request refused: {refused}`)
			end
		end
		if not acted and battle.phase == "Planning" then
			-- P15: everyone passed on their own (all out of cards): the round plays when its (short) timer ends.
			now = math.max(now, battle.deadline or now)
			Battle.tick(battle)
		end
	end
	local won = battle.outcome == "Victory"
	local health, maxHealth = 0, 0
	for _, p in battle.order do
		if p.kind == "Player" then
			health += math.max(0, p.health)
			maxHealth += p.maxHealth
		end
	end
	return {
		won = won,
		rounds = battle.round,
		timedOut = not won and #Battle.living(battle, "Players") > 0 and reason ~= "OutOfSpells",
		damage = damage,
		energy = energy,
		healthLeft = if maxHealth > 0 then health / maxHealth else 0,
		exhausted = exhausted,
		outOfSpells = reason == "OutOfSpells",
		teamUps = teamUps,
		fizzles = fizzles,
		casts = casts,
		attackEnergy = attackEnergy,
		supportEnergy = supportEnergy,
	}
end

-- One deck per player (false: the prototype deck, 2 of each spell). `encounterId`: the enemies
-- (BattleRules.Encounters); nil: the Hollow Sentinel. `level`: the bots' level for growth (G26); nil: 1.
function BalanceSim.runParty(
	decks: { Deck | false },
	battles: number,
	seed: number,
	encounterId: string?,
	level: number?
): Stats
	local rng = seededRng(seed)
	local wins, totalRounds, shortest, longest, timeouts = 0, 0, math.huge, 0, 0
	local damage, energy, healthLeft = 0, 0, 0
	local exhausted, outOfSpells, teamUps, fizzles = 0, 0, 0, 0
	local casts, attackEnergy, supportEnergy = {}, 0, 0
	for _ = 1, battles do
		local r = playOne(decks, rng, encounterId, level)
		exhausted += if r.exhausted then 1 else 0
		outOfSpells += if r.outOfSpells then 1 else 0
		teamUps += r.teamUps
		fizzles += r.fizzles
		for id, n in r.casts do
			casts[id] = (casts[id] or 0) + n
		end
		attackEnergy += r.attackEnergy
		supportEnergy += r.supportEnergy
		wins += if r.won then 1 else 0
		timeouts += if r.timedOut then 1 else 0
		totalRounds += r.rounds
		shortest = math.min(shortest, r.rounds)
		longest = math.max(longest, r.rounds)
		damage += r.damage
		energy += r.energy
		healthLeft += if r.won then r.healthLeft else 0
	end
	return {
		battles = battles,
		wins = wins,
		winRate = wins / battles,
		averageRounds = totalRounds / battles,
		shortest = shortest,
		longest = longest,
		timeouts = timeouts,
		damagePerEnergy = if energy > 0 then damage / energy else 0,
		healthLeft = if wins > 0 then healthLeft / wins else 0,
		exhausted = exhausted,
		outOfSpells = outOfSpells,
		teamUps = teamUps / battles,
		fizzles = fizzles / battles,
		casts = casts,
		attackEnergy = attackEnergy,
		supportEnergy = supportEnergy,
	}
end

-- Every player uses the same `deck` (see runParty).
function BalanceSim.run(
	playerCount: number,
	battles: number,
	seed: number,
	deck: Deck?,
	encounterId: string?,
	level: number?
): Stats
	local decks: { Deck | false } = {}
	for i = 1, playerCount do
		decks[i] = deck or false
	end
	return BalanceSim.runParty(decks, battles, seed, encounterId, level)
end

-- G30: the deck a player of `school` has at `level` with no other changes: the starter deck plus two copies of every
-- spell of their own school unlocked by then (ProgressionConfig.Unlocks), up to the deck size limit.
-- P14: `counters`: deck one Steady Roots (in place of one off-school starter card) for an enemy with interrupts. A
-- counter spell (Focus) otherwise only goes in when there is room after every other unlock, like a player would.
local function isCounter(spell: SpellConfig.Spell): boolean
	return effectOf(spell, "Focus") ~= nil
end

-- P15: `capacity`: the deck size limit (default ProgressionConfig.Deck.MaxSize). Past two copies of every unlock, the
-- room left goes to a third copy (ProgressionConfig.Deck.MaxCopies) of its own spells, newest unlock first, then of
-- its starter cards.
function BalanceSim.schoolDeck(school: string, level: number, counters: boolean?, capacity: number?): Deck
	local limit = capacity or ProgressionConfig.Deck.MaxSize
	local deck: Deck = table.clone(ProgressionConfig.StarterDecks[school :: any] :: any)
	local size = 0
	for _, copies in deck do
		size += copies
	end
	local own = {}
	for spellId, unlock in ProgressionConfig.Unlocks do
		local spell = SpellConfig.ById[spellId]
		if spell and spell.school == school and unlock.own <= level and not deck[spellId] then
			table.insert(own, { id = spellId, at = unlock.own })
		end
	end
	table.sort(own, function(a, b)
		local ca, cb = isCounter(SpellConfig.ById[a.id]), isCounter(SpellConfig.ById[b.id])
		if ca ~= cb then
			return cb -- P14: counters last
		end
		return if a.at ~= b.at then a.at < b.at else a.id < b.id
	end)
	for _, entry in own do
		if size + 2 <= limit then
			deck[entry.id] = 2
			size += 2
		end
	end
	if limit > ProgressionConfig.Deck.MaxSize then
		local more = {}
		for i = #own, 1, -1 do
			table.insert(more, own[i].id)
		end
		local starters = {}
		for spellId in deck do
			if not table.find(more, spellId) then
				table.insert(starters, spellId)
			end
		end
		table.sort(starters)
		table.move(starters, 1, #starters, #more + 1, more)
		for _, spellId in more do
			local copies = deck[spellId] or 0
			if copies > 0 and copies < ProgressionConfig.Deck.MaxCopies and size < limit then
				deck[spellId] = copies + 1
				size += 1
			end
		end
	end
	if counters then
		for _, entry in own do
			if isCounter(SpellConfig.ById[entry.id]) and not deck[entry.id] then
				for spellId, copies in deck do
					if SpellConfig.ById[spellId].school ~= school and copies > 0 then
						deck[spellId] = if copies > 1 then copies - 1 else nil
						deck[entry.id] = 1
						break
					end
				end
			end
		end
	end
	return deck
end

-- P16B: a deck of up to `size` cards and `copies` of a spell, from what `school` has at `level` (its starter deck's
-- spells, its own unlocks; no other school's unlocks), in priority order: attacks first (best damage per energy), then
-- the rest. Copies go round by round (one more of each, in that order) so a small deck keeps its variety. The deck
-- can be smaller than `size` when there aren't enough spells for it.
function BalanceSim.buildDeck(school: string, level: number, size: number, copies: number): Deck
	local pool = {}
	for spellId in ProgressionConfig.StarterDecks[school :: any] :: any do
		pool[spellId] = true
	end
	for spellId, unlock in ProgressionConfig.Unlocks do
		local spell = SpellConfig.ById[spellId]
		if spell and spell.school == school and unlock.own <= level then
			pool[spellId] = true
		end
	end
	local list = {}
	for spellId in pool do
		local spell = SpellConfig.ById[spellId]
		local damage = EnemyAI.averageDamage(spell)
		local rank = if damage > 0 then damage / math.max(1, spell.cost) else -1
		if spell.targeting == "AllEnemies" then
			rank *= 1.3
		end
		table.insert(list, { id = spellId, rank = rank })
	end
	table.sort(list, function(a, b)
		return if a.rank ~= b.rank then a.rank > b.rank else a.id < b.id
	end)
	local deck: Deck = {}
	local total = 0
	for _ = 1, copies do
		for _, entry in list do
			if total < size then
				deck[entry.id] = (deck[entry.id] or 0) + 1
				total += 1
			end
		end
	end
	return deck
end

return BalanceSim
