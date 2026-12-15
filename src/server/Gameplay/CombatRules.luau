--!strict
-- Combat gameplay rules (G10). Owner: G. Implements Battle.Rules (T10) with the spell config and battle rules
-- from G00: decks, drawing, energy, spell effects (damage, shield, burn), end-of-round burns and the enemy AI.
-- Create one per battle: CombatRules.new().

local Battle = require("../Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local Deck = require("./Deck")
local EnemyAI = require("./EnemyAI")
local Initiative = require("./Initiative")
local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")
local ReactionRules = require("@game/ReplicatedStorage/Shared/Spells/ReactionRules")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant
type PresentationEvent = CombatTypes.PresentationEvent
type CastIntent = CombatTypes.CastIntent
type Spell = SpellConfig.Spell

-- Per-participant numbers that depend on the battle (enemies scale with the player count).
type Scaling = { handSize: number, energyGain: number, energyStart: number, energyMax: number, actions: number }

local CombatRules = {}

-- Spell damage after the caster's equipment power bonus (percent), rounded down.
function CombatRules.boosted(caster: Participant, amount: number): number
	local power = caster.loadout and caster.loadout.bonusPower or 0
	-- Negative power (weak enemies, G24) takes damage off, never below zero.
	return if power ~= 0 then math.max(0, math.floor(amount * (1 + power / 100))) else amount
end

-- Damage that hits shield first, then health. Returns (health lost, shield absorbed).
function CombatRules.applyDamage(target: Participant, amount: number): (number, number)
	local absorbed = math.min(target.shield, amount)
	target.shield -= absorbed
	local lost = math.min(target.health, amount - absorbed)
	target.health -= lost
	if target.shield <= 0 then
		target.shieldSchool, target.shieldCasterId = nil, nil -- P7
	end
	return lost, absorbed
end

-- Adds a burn. The limit counts per caster (G25), so two Ember players don't push each other's burns off: when this
-- caster already has the limit on the target, their own burn with the fewest turns left is replaced.
function CombatRules.addBurn(target: Participant, damagePerTurn: number, turns: number, casterId: string?)
	local shortest: number? = nil
	local count = 0
	for i, burn in target.burns do
		if burn.casterId == casterId then
			count += 1
			if not shortest or burn.turnsLeft < target.burns[shortest].turnsLeft then
				shortest = i
			end
		end
	end
	if count >= BattleRules.MaxBurnsPerTarget and shortest then
		table.remove(target.burns, shortest)
	end
	table.insert(target.burns, { damagePerTurn = damagePerTurn, turnsLeft = turns, casterId = casterId })
end

-- G29: the enemy kind a participant is (nil for players), for school strengths.
-- P9: percent more (negative: less) spell damage a Colossus takes this round: Vulnerable, or guarding.
function CombatRules.stanceTaken(battle: Battle, target: Participant): number
	if target.kind ~= "Enemy" then
		return 0
	end
	local kind = BattleRules.Enemies[target.enemyKind or ""]
	if not kind then
		return 0
	end
	if kind.Storm and target.vulnerableRound and target.vulnerableRound >= battle.round then
		return kind.Storm.vulnerablePercent
	end
	if kind.Stances and BattleRules.stanceOf(kind, battle.round) == "Guard" then
		return -kind.Stances.guardPercent
	end
	return 0
end

local function kindOf(p: Participant): BattleRules.EnemyKind?
	if p.kind ~= "Enemy" then
		return nil
	end
	return BattleRules.Enemies[p.enemyKind or BattleRules.Enemy.Id]
end

-- G29: whether a spell deals damage (directly or by burning), so it uses up the caster's charm and weakness.
local function dealsDamage(spell: Spell): boolean
	for _, effect in spell.effects do
		if effect.kind == "Damage" or effect.kind == "Burn" then
			return true
		end
	end
	return false
end

-- G29: `amount` with `percent` more (negative: less), never below zero.
-- P7b Second Wind: extra heal percent when a Verdant player's heal reaches another player holding Momentum.
local function secondWind(caster: Participant, spell: Spell, target: Participant): number
	return ReactionRules.secondWind(caster :: any, spell, target :: any) -- P10p: shared with the HUD's previews
end

-- P10p: a Reaction event, with who set it up and how it counts (ReactionRules.classify).
local function reactionEvent(
	id: string,
	caster: Participant,
	target: Participant,
	setters: { string }
): PresentationEvent
	local category, partners = ReactionRules.classify(caster :: any, setters)
	return {
		kind = "Reaction",
		reaction = id :: any,
		sourceId = caster.id,
		targetId = target.id,
		category = category,
		partners = partners,
	} :: any
end

local function scaled(amount: number, percent: number): number
	return math.max(0, math.floor(amount * (1 + percent / 100)))
end

-- G29: freezes `target` for next round, unless it is already frozen or resting from a freeze. Returns whether it took.
function CombatRules.freeze(battle: Battle, target: Participant): boolean
	local next = battle.round + 1
	if CombatRules.resting(target, next) then
		return false
	end
	target.frozenRound = next
	return true
end

-- G43: whether `target` is still resting from its last lost action (a freeze or an interrupt) in `round`.
function CombatRules.resting(target: Participant, round: number): boolean
	local last = math.max(target.frozenRound or -math.huge, target.interruptRound or -math.huge)
	return round <= last + BattleRules.FreezeResistRounds
end

-- P3: whether `target` is burning, marked, frozen (now or next round), stunned this round or weakened.
function CombatRules.afflicted(battle: Battle, target: Participant): boolean
	return #target.burns > 0
		or target.mark > 0
		or (target.frozenRound ~= nil and target.frozenRound >= battle.round)
		or target.interruptRound == battle.round
		or target.weakness > 0
end

-- P6: percent less spell damage a Zephyr takes from foes while it holds Momentum (BattleRules.Momentum.Guard each).
function CombatRules.momentumGuard(caster: Participant, target: Participant): number
	if caster.team == target.team then
		return 0
	end
	return target.momentum * BattleRules.Momentum.Guard
end

-- G43: the target's next action this round fizzles, unless it is resting from a freeze or interrupt. Returns whether
-- it took.
function CombatRules.interrupt(battle: Battle, target: Participant): boolean
	if CombatRules.resting(target, battle.round) then
		return false
	end
	target.interruptRound = battle.round
	return true
end

local function isValidTarget(spell: Spell, caster: Participant, target: Participant?): boolean
	if spell.targeting == "FallenAlly" then
		-- G44: a teammate who has fallen (and been reported), is still here and hasn't been brought back before.
		return target ~= nil
			and target ~= caster
			and target.team == caster.team
			and target.health <= 0
			and target.defeated
			and not target.revived
			and (target.kind ~= "Player" or target.connected)
	end
	if not target or target.health <= 0 then
		return false
	end
	if target.kind == "Player" and not target.connected and target.team ~= caster.team then
		return false -- disconnected players can't be attacked (G21)
	end
	if spell.targeting == "SingleAlly" or spell.targeting == "AllAllies" then
		return target.team == caster.team
	end
	return target.team ~= caster.team -- SingleEnemy, and AllEnemies (any living enemy id names the group)
end

local function foesOf(battle: Battle, caster: Participant): { Participant }
	return Battle.targetable(battle, if caster.team == "Players" then "Enemies" else "Players")
end

function CombatRules.new(): Battle.Rules
	local scaling: { [string]: Scaling } = {}

	local function playerCount(battle: Battle): number
		local count = 0
		for _, p in battle.order do
			if p.kind == "Player" then
				count += 1
			end
		end
		return count
	end

	-- One participant's health, deck and energy for this battle (P9: also for an enemy summoned mid-battle).
	local function setupOne(battle: Battle, p: Participant, players: number)
		local kind = if p.kind == "Enemy"
			then BattleRules.Enemies[p.enemyKind or BattleRules.Enemy.Id] or BattleRules.Enemy
			else nil
		local scale = if kind then BattleRules.enemyActions(players, kind) else 1
		local loadout = p.loadout
		local bonusEnergy = if kind then 0 else math.max(0, loadout and loadout.bonusEnergy or 0) -- levels (G26)
		scaling[p.id] = {
			handSize = (if kind then kind.HandSize else BattleRules.Player.HandSize) * scale,
			energyStart = (BattleRules.Energy.Start + bonusEnergy) * scale,
			energyGain = BattleRules.Energy.PerRound * scale,
			energyMax = BattleRules.Energy.Max * scale,
			actions = scale,
		}
		if kind then
			p.maxHealth = BattleRules.enemyHealth(players, kind)
			local enemyDeck = {}
			for spellId, copies in kind.Deck do
				enemyDeck[spellId] = copies * scale
			end
			p.deck = Deck.build(battle, enemyDeck)
			p.loadout = if kind.Power ~= 0 then { bonusPower = kind.Power } else nil
			p.initiative = kind.Initiative -- G42: its character modifier (nil: 0)
		else
			local own = loadout and loadout.deck
			local playerDeck = {}
			for _, spellId in BattleRules.Player.PrototypeSpells do
				playerDeck[spellId] = BattleRules.Player.CopiesPerSpell
			end
			p.maxHealth = BattleRules.Player.MaxHealth + math.max(0, loadout and loadout.bonusHealth or 0)
			p.deck = Deck.build(battle, if own and next(own) then own else playerDeck)
		end
		p.health = p.maxHealth
		p.energy = 0
	end

	local function setup(battle: Battle)
		local players = playerCount(battle)
		for _, p in battle.order do
			setupOne(battle, p, players)
		end
	end

	-- P12: a player walked in. Set them up like anyone else, then make the enemies what they would be for a party of
	-- this size from the start (BattleRules.enemyHealth and enemyActions): each living enemy gains the health
	-- difference (current health goes up by the same amount: nothing is reset or healed beyond it) and the actions,
	-- hand, energy and deck copies of the bigger party. Fallen enemies stay fallen. Then the encounter's
	-- reinforcements take free enemy seals (never past BattleRules.MaxEnemies).
	local function join(battle: Battle, p: Participant, reinforcements: { string }): { PresentationEvent }
		local events: { PresentationEvent } = {}
		local players = playerCount(battle)
		setupOne(battle, p, players)
		for _, q in battle.order do
			local kind = if q.kind == "Enemy" then BattleRules.Enemies[q.enemyKind or BattleRules.Enemy.Id] else nil
			local s = scaling[q.id]
			if kind and s and q.health > 0 then
				local gained = BattleRules.enemyHealth(players, kind) - BattleRules.enemyHealth(players - 1, kind)
				q.maxHealth += gained
				q.health += gained
				local before, after = s.actions, BattleRules.enemyActions(players, kind)
				if after > before then
					s.handSize = s.handSize // before * after
					s.energyGain = s.energyGain // before * after
					s.energyMax = s.energyMax // before * after
					s.actions = after
					for spellId, copies in kind.Deck do
						for _ = 1, copies * (after - before) do
							table.insert(q.deck, { cardId = Battle.newCardId(battle), spellId = spellId })
						end
					end
					Deck.shuffle(battle, q.deck)
				end
			end
		end
		for _, kindId in reinforcements do
			local kind = BattleRules.Enemies[kindId]
			if kind then
				local same = 0
				for _, q in battle.order do
					if q.enemyKind == kindId then
						same += 1
					end
				end
				local q = Battle.reinforce(battle, kindId, `{kind.DisplayName} {same + 1}`)
				if q then
					setupOne(battle, q, players)
					table.insert(events, { kind = "Reinforced", participantId = q.id, enemyKind = kindId })
				end
			end
		end
		return events
	end

	-- P9: the Colossus's storm grows each round (more while guarding); full, it empties into its storm spell.
	local function storms(battle: Battle): { PresentationEvent }
		local events: { PresentationEvent } = {}
		for _, p in battle.order do
			local kind = if p.kind == "Enemy" then BattleRules.Enemies[p.enemyKind or ""] else nil
			local storm = kind and kind.Storm
			if storm and p.health > 0 and not (p.vulnerableRound and p.vulnerableRound >= battle.round) then
				local gain = storm.perRound
				if BattleRules.stanceOf(kind, battle.round) == "Guard" then
					gain += storm.guardBonus
				end
				p.storm = math.min(storm.max, (p.storm or 0) + gain)
				if p.storm >= storm.max and not p.charging then
					p.storm = 0
					table.insert(p.hand, { cardId = Battle.newCardId(battle), spellId = storm.spell })
					table.insert(events, { kind = "StatusTick", targetId = p.id, status = "Storm", amount = storm.max })
				end
			end
		end
		return events
	end

	-- P9: bosses below a phase's health line start it (BattleRules.BossPhase), at the start of a round.
	local function bossPhases(battle: Battle): { PresentationEvent }
		local events: { PresentationEvent } = {}
		local players = playerCount(battle)
		for _, p in table.clone(battle.order) do
			local kind = if p.kind == "Enemy" then BattleRules.Enemies[p.enemyKind or ""] else nil
			local phases = kind and kind.Phases
			if phases and p.health > 0 then
				for i = (p.bossPhase or 0) + 1, #phases do
					local phase = phases[i]
					if p.health * 100 >= p.maxHealth * phase.below then
						break
					end
					p.bossPhase = i
					table.insert(events, { kind = "BossPhase", participantId = p.id, phase = i, name = phase.name })
					local s = scaling[p.id]
					if phase.energyBonus and s then
						s.energyGain += phase.energyBonus * s.actions
						s.energyMax += phase.energyBonus * s.actions
					end
					if phase.addCards then
						for spellId, copies in phase.addCards do
							for _ = 1, copies * (if s then s.actions else 1) do
								table.insert(p.deck, { cardId = Battle.newCardId(battle), spellId = spellId })
							end
						end
						Deck.shuffle(battle, p.deck)
					end
					if phase.toHand then
						table.insert(p.hand, { cardId = Battle.newCardId(battle), spellId = phase.toHand })
					end
					local summonKind = phase.summon and BattleRules.Enemies[phase.summon]
					if summonKind and phase.summon then
						local count = (phase.summonPerPlayer or 1) * players
						for n = 1, count do
							local name = if count > 1 then `{summonKind.DisplayName} {n}` else summonKind.DisplayName
							local q = Battle.summon(battle, p, phase.summon, name)
							if q then
								setupOne(battle, q, players)
								table.insert(events, {
									kind = "Summoned",
									participantId = q.id,
									sourceId = p.id,
									enemyKind = phase.summon,
								})
							end
						end
					end
				end
			end
		end
		return events
	end

	local function startRound(battle: Battle): { PresentationEvent }
		local events = bossPhases(battle) -- P9: before energy and draws, so a summon gets its first hand now
		for _, event in storms(battle) do
			table.insert(events, event)
		end
		for _, p in battle.order do
			local s = scaling[p.id]
			if p.health > 0 and s then
				-- P12: a player who joined mid-battle starts with the round-one energy too.
				local gain = if battle.round == 1 or p.joinedRound == battle.round then s.energyStart else s.energyGain
				p.energy = math.min(s.energyMax, p.energy + gain)
				Deck.drawTo(battle, p, s.handSize)
			end
		end
		-- P10c: a scripted enemy holds only this round's spell, and the energy for it.
		for _, p in battle.order do
			local kind = if p.kind == "Enemy" then BattleRules.Enemies[p.enemyKind or ""] else nil
			local script = kind and kind.Script
			if script and #script > 0 and p.health > 0 then
				local spell = SpellConfig.ById[script[math.min(battle.round, #script)]]
				table.clear(p.hand)
				if spell then
					table.insert(p.hand, { cardId = Battle.newCardId(battle), spellId = spell.id })
					p.energy = math.max(p.energy, spell.cost)
				end
			end
		end
		return events -- draws are private; snapshots and hands carry the new state
	end

	-- The spell a card in the caster's hand casts, or the wand's (P17) for its card when the battle has the wand.
	local function castSpell(battle: Battle, caster: Participant, cardId: string): Spell?
		if cardId == BattleRules.Wand.CardId then
			local id = Battle.wandSpell(battle, caster) -- P17: their wand's (Equipment)
			return if id then SpellConfig.ById[id] else nil
		end
		local index = Deck.findInHand(caster, cardId)
		return if index then SpellConfig.ById[caster.hand[index].spellId] else nil
	end

	local function checkCast(battle: Battle, caster: Participant, intent: CastIntent): CombatTypes.RejectReason?
		local spell = castSpell(battle, caster, intent.cardId)
		if not spell then
			return "NotInHand"
		end
		if spell.cost > caster.energy then
			return "NotEnoughEnergy"
		end
		if not isValidTarget(spell, caster, Battle.participant(battle, intent.targetId)) then
			return "BadTarget"
		end
		return nil
	end

	-- Lands a spell: picks its targets now, pays (`pay`, nil for a released charge, already paid) and applies its effects.
	local land: (Battle, Participant, SpellConfig.Spell, string, (() -> ())?) -> { PresentationEvent }

	local function resolveCast(battle: Battle, caster: Participant, intent: CastIntent): { PresentationEvent }
		local spell = castSpell(battle, caster, intent.cardId) -- P17: the wand's card is never in the hand
		if not spell or spell.cost > caster.energy then
			return {} -- can't happen for checked intents; never let a cast go through unpaid
		end
		-- G29: frozen this round: the turn is lost (every action), the card and energy stay.
		if caster.frozenRound == battle.round then
			if caster.frozenShown == battle.round then
				return {}
			end
			caster.frozenShown = battle.round
			return { { kind = "StatusTick", targetId = caster.id, status = "Freeze", amount = 0 } }
		end
		-- G43: interrupted this round: this one action fizzles; later ones go ahead. P14: it spends its card and energy
		-- (BattleRules.Interrupt.SpendsAction) and does nothing else: no damage, healing, charges or team-ups.
		if caster.interruptRound == battle.round and caster.interruptShown ~= battle.round then
			caster.interruptShown = battle.round
			if BattleRules.Interrupt.SpendsAction then
				caster.energy -= spell.cost
				Deck.discardFromHand(caster, intent.cardId)
			end
			-- P13: names the spell that fizzled, so every screen plays its school's fizzle.
			return {
				{ kind = "StatusTick", targetId = caster.id, status = "Interrupt", amount = 0, spellId = spell.id },
			}
		end

		-- P9: a charged spell is paid now and only winds up; it lands when released (resolveRelease), `charge` rounds on.
		if spell.charge then
			caster.energy -= spell.cost
			Deck.discardFromHand(caster, intent.cardId)
			caster.charging = { spellId = spell.id, targetId = intent.targetId, round = battle.round + spell.charge }
			return {
				{
					kind = "ChargeStarted",
					casterId = caster.id,
					spellId = spell.id,
					targetId = intent.targetId,
					landsRound = battle.round + spell.charge,
				},
			}
		end
		return land(battle, caster, spell, intent.targetId, function()
			caster.energy -= spell.cost
			Deck.discardFromHand(caster, intent.cardId)
		end)
	end

	-- P9: after its storm spell goes off or is broken, a Colossus is Vulnerable for a while (BattleRules.Storm).
	local function staggered(battle: Battle, caster: Participant, spellId: string, events: { PresentationEvent })
		local storm = kindOf(caster) and (kindOf(caster) :: BattleRules.EnemyKind).Storm
		if storm and spellId == storm.spell and caster.health > 0 then
			caster.vulnerableRound = battle.round + storm.vulnerableRounds
			table.insert(events, {
				kind = "StatusApplied",
				targetId = caster.id,
				status = "Vulnerable",
				amount = storm.vulnerablePercent,
				turns = storm.vulnerableRounds,
			})
		end
	end

	-- P9: a charge winding up this round goes off: unless a freeze or interrupt breaks it first (then it is lost).
	local function resolveRelease(battle: Battle, caster: Participant): { PresentationEvent }
		local charging = caster.charging
		if not charging then
			return {}
		end
		caster.charging = nil
		local spell = SpellConfig.ById[charging.spellId]
		local frozen = caster.frozenRound == battle.round
		local interrupted = caster.interruptRound == battle.round and caster.interruptShown ~= battle.round
		if frozen or interrupted then
			local broken: { PresentationEvent } = {}
			staggered(battle, caster, charging.spellId, broken)
			if interrupted then
				caster.interruptShown = battle.round
			else
				caster.frozenShown = battle.round
			end
			table.insert(broken, 1, {
				kind = "ChargeBroken",
				casterId = caster.id,
				spellId = charging.spellId,
				reason = if frozen then "Freeze" else "Interrupt",
			})
			return broken
		end
		if not spell then
			return {}
		end
		local events = land(battle, caster, spell, charging.targetId, nil)
		staggered(battle, caster, charging.spellId, events)
		return events
	end

	function land(battle: Battle, caster: Participant, spell: SpellConfig.Spell, targetId: string, pay: (() -> ())?)
		-- Targets, re-checked now: someone may have fallen earlier this round.
		local targets: { Participant } = {}
		if spell.targeting == "AllEnemies" then
			targets = foesOf(battle, caster)
		elseif spell.targeting == "AllAllies" then
			targets = Battle.targetable(battle, caster.team) -- the caster and every ally still in the fight (G27)
		else
			local target = Battle.participant(battle, targetId)
			if not isValidTarget(spell, caster, target) then
				if spell.targeting == "FallenAlly" then
					-- G44: whoever it was for is back or gone; another fallen ally, or nothing (and nothing is paid).
					target = nil
					for _, p in battle.order do
						if not target and isValidTarget(spell, caster, p) then
							target = p
						end
					end
				elseif spell.targeting == "SingleAlly" then
					target = caster
				else
					local foes = foesOf(battle, caster)
					target = if #foes > 0 then foes[Battle.randomInt(battle, 1, #foes)] else nil
				end
			end
			-- G37: a taunting foe draws single-target spells aimed at its side (re-checked now, so a taunt cast
			-- earlier this round already counts).
			if target and spell.targeting == "SingleEnemy" then
				local taunting = Battle.taunting(battle, target.team)
				if #taunting > 0 and not table.find(taunting, target) then
					target = taunting[1]
				end
			end
			if target then
				table.insert(targets, target)
			end
		end
		if #targets == 0 then
			return {}
		end

		if pay then
			pay()
		end

		-- P6: Wind Veil and Deflection take the next enemy spell aimed only at that player (not charged attacks).
		local warded: PresentationEvent? = nil
		local ward = targets[1]
		if
			spell.targeting == "SingleEnemy"
			and not spell.charge
			and caster.team ~= ward.team
			and dealsDamage(spell)
		then
			if ward.evadeRound and ward.evadeRound >= battle.round then
				ward.evadeRound = nil
				ward.wardRestRound = battle.round + BattleRules.WardRestRounds
				caster.charm, caster.weakness = 0, 0
				return {
					{ kind = "SpellCast", casterId = caster.id, spellId = spell.id, targetId = ward.id },
					{ kind = "StatusTick", targetId = ward.id, status = "Evade", amount = 0 },
				}
			elseif ward.deflectRound and ward.deflectRound >= battle.round then
				ward.deflectRound = nil
				ward.wardRestRound = battle.round + BattleRules.WardRestRounds
				local onto = caster
				for _, p in battle.order do
					if onto == caster and p.team == caster.team and p ~= caster and p.health > 0 then
						onto = p
					end
				end
				targets = { onto }
				warded = { kind = "StatusTick", targetId = ward.id, status = "Deflect", amount = 0 }
			end
		end

		local events: { PresentationEvent } = {}
		if warded then
			table.insert(events, warded)
		end
		table.insert(events, { kind = "SpellCast", casterId = caster.id, spellId = spell.id, targetId = targets[1].id })
		-- G29: the caster's charm and weakness apply to this whole spell, then are used up.
		local modifier = 0
		if dealsDamage(spell) and not spell.basic then -- P17: the wand neither uses nor spends them
			modifier = caster.charm - caster.weakness
			caster.charm = 0
			caster.weakness = 0
		end
		-- P5: an empowered spell spends all the caster's school charges (Vitality; P6: Momentum) for more damage and
		-- healing.
		local empowered = 0
		if spell.empower then
			local zephyr = spell.school == "Zephyr"
			local charges = if zephyr then caster.momentum else caster.vitality
			if charges > 0 then
				empowered = spell.empower * charges
				table.insert(events, {
					kind = "StatusTick",
					targetId = caster.id,
					status = if zephyr then "Momentum" else "Vitality",
					amount = charges,
				})
				if zephyr then
					caster.momentum = 0
				else
					caster.vitality = 0
				end
			end
		end
		-- P7 Stormguard: a Tempest player holding a Glacier ally's shield hits harder with this whole spell.
		local stormguard = ReactionRules.stormguard(caster :: any, spell)
		if stormguard > 0 then
			modifier += stormguard
			table.insert(events, reactionEvent("Stormguard", caster, caster, { caster.shieldCasterId :: string }))
		end
		local healedTotal = 0 -- P5: health this spell actually restored (for Vitality)
		for _, target in targets do
			local kind = kindOf(target)
			local held = false -- P14: this spell's damage to the target was all soaked by its shield
			for _, effect in spell.effects do
				if target.health <= 0 and effect.kind ~= "Revive" then
					break
				end
				if effect.kind == "Revive" then
					-- G44: back with a clean slate (no shield, burns or other effects), once per battle.
					if target.health <= 0 and not target.revived then
						target.health = math.max(1, math.floor(target.maxHealth * effect.percent / 100))
						target.defeated = false
						target.revived = true
						target.shield, target.shieldSchool, target.shieldCasterId = 0, nil, nil
						table.clear(target.burns)
						target.charm, target.weakness, target.mark, target.reflect = 0, 0, 0, 0
						target.regen, target.tauntRound, target.frozenRound, target.interruptRound = nil, nil, nil, nil
						target.bond, target.vitality = nil, 0 -- P5
						target.haste, target.delay = nil, nil -- G42
						target.momentum, target.evadeRound, target.deflectRound, target.wardRestRound = 0, nil, nil, nil -- P6
						target.focusedRound = nil -- P14
						table.insert(events, {
							kind = "Revived",
							sourceId = caster.id,
							targetId = target.id,
							health = target.health,
						})
					end
				elseif effect.kind == "Damage" then
					local amount = CombatRules.boosted(caster, Battle.randomInt(battle, effect.min, effect.max))
					-- P3: some spells hit harder on a target that is already afflicted (checked before a mark goes off).
					local bonus = 0
					if effect.afflictedBonus and CombatRules.afflicted(battle, target) then
						bonus = effect.afflictedBonus
					end
					-- G36: a mark on the target goes off on the first spell damage it takes, from anyone, then is gone.
					local mark = if spell.basic then 0 else target.mark -- P17: the wand doesn't set off a mark
					if mark > 0 then
						target.mark = 0
						table.insert(
							events,
							{ kind = "StatusTick", targetId = target.id, status = "Mark", amount = mark }
						)
					end
					amount = BattleRules.schoolDamage(
						kind,
						spell.school,
						scaled(
							amount,
							modifier
								+ mark
								+ bonus
								+ empowered
								+ CombatRules.stanceTaken(battle, target)
								- CombatRules.momentumGuard(caster, target)
						)
					)
					-- P5: a Life Bond on the target sends part of an enemy's hit to the ally who cast it.
					local partner: Participant? = nil
					local shared = 0
					local bond = target.bond
					if bond and bond.untilRound >= battle.round and caster.team ~= target.team then
						local p = Battle.participant(battle, bond.casterId)
						if p and p ~= target and p.health > 0 and (p.kind ~= "Player" or p.connected) then
							partner = p
							shared = math.floor(amount * bond.percent / 100)
							amount -= shared
						end
					end
					local lost, absorbed = CombatRules.applyDamage(target, amount)
					held = lost == 0 and absorbed > 0
					table.insert(events, {
						kind = "Damage",
						sourceId = caster.id,
						targetId = target.id,
						amount = lost,
						absorbed = absorbed,
						spellId = spell.id,
					})
					if partner and shared > 0 then
						table.insert(
							events,
							{ kind = "StatusTick", targetId = target.id, status = "Bond", amount = shared }
						)
						local lostShared, absorbedShared = CombatRules.applyDamage(partner, shared)
						table.insert(events, {
							kind = "Damage",
							sourceId = caster.id,
							targetId = partner.id,
							amount = lostShared,
							absorbed = absorbedShared,
						})
					end
					-- G38: a reflecting target sends part of the hit (shield included) back to a foe who cast it.
					-- Reflected damage is applied here directly, so it can never be reflected again.
					if target.reflect > 0 and caster.team ~= target.team and caster.health > 0 then
						local back =
							math.min(target.reflect, math.floor((lost + absorbed) * BattleRules.ReflectPercent / 100))
						if back > 0 then
							target.reflect -= back
							table.insert(
								events,
								{ kind = "StatusTick", targetId = target.id, status = "Reflect", amount = back }
							)
							local lostBack, absorbedBack = CombatRules.applyDamage(caster, back)
							table.insert(events, {
								kind = "Damage",
								sourceId = target.id,
								targetId = caster.id,
								amount = lostBack,
								absorbed = absorbedBack,
							})
						end
					end
					-- G40 Thermal Shatter: frost on a burning target ends every burn on it and lands what was left at once.
					local burst = ReactionRules.shatter(caster :: any, spell, target :: any)
					if burst then
						local setters = ReactionRules.burnSetters("ThermalShatter", caster :: any, target :: any)
						table.clear(target.burns)
						table.insert(events, reactionEvent("ThermalShatter", caster, target, setters))
						local lostBurst, absorbedBurst = CombatRules.applyDamage(target, burst)
						table.insert(events, {
							kind = "Damage",
							sourceId = caster.id,
							targetId = target.id,
							amount = lostBurst,
							absorbed = absorbedBurst,
							reaction = "ThermalShatter",
						})
					end
					-- P7 Overcharge: lightning on a target burning from someone else takes a turn off each of those burns
					-- and lands their ticks at once.
					local ticks = ReactionRules.overchargeTicks(caster :: any, spell, target :: any)
					if ticks > 0 then
						local setters = ReactionRules.burnSetters("Overcharge", caster :: any, target :: any)
						for i = #target.burns, 1, -1 do
							local burn = target.burns[i]
							if ReactionRules.burnCounts("Overcharge", caster :: any, burn) then
								burn.turnsLeft -= 1
								if burn.turnsLeft <= 0 then
									table.remove(target.burns, i)
								end
							end
						end
						table.insert(events, reactionEvent("Overcharge", caster, target, setters))
						local surge = ReactionRules.overchargeBurst(ticks)
						local lostBurst, absorbedBurst = CombatRules.applyDamage(target, surge)
						table.insert(events, {
							kind = "Damage",
							sourceId = caster.id,
							targetId = target.id,
							amount = lostBurst,
							absorbed = absorbedBurst,
							reaction = "Overcharge",
						})
					end
					-- P7b Wildfire: wind on a target burning from someone else fans each of those burns, once per burn.
					if ReactionRules.wildfire(caster :: any, spell, target :: any) then
						local setters = ReactionRules.burnSetters("Wildfire", caster :: any, target :: any)
						local hottest: Battle.Burn? = nil
						for _, burn in target.burns do
							if ReactionRules.burnCounts("Wildfire", caster :: any, burn) then
								burn.fanned = true
								burn.damagePerTurn = ReactionRules.fanned(burn.damagePerTurn)
								if not hottest or burn.damagePerTurn > hottest.damagePerTurn then
									hottest = burn
								end
							end
						end
						if hottest then
							table.insert(events, reactionEvent("Wildfire", caster, target, setters))
							table.insert(events, {
								kind = "StatusApplied",
								targetId = target.id,
								status = "Burn",
								amount = hottest.damagePerTurn,
								turns = hottest.turnsLeft,
							})
						end
					end
					-- P7b Thunderstorm: lightning on a target an ally's wind slowed arcs part of the hit to every other
					-- foe (single-target spells only; the arcs set off nothing).
					if ReactionRules.thunderstorm(caster :: any, spell, target :: any, battle.round) then
						local slowed = target.delay :: Battle.Tempo
						local arc = ReactionRules.arc(lost + absorbed)
						local others = {}
						for _, foe in foesOf(battle, caster) do
							if foe ~= target and foe.health > 0 then
								table.insert(others, foe)
							end
						end
						if arc > 0 and #others > 0 then
							table.insert(
								events,
								reactionEvent("Thunderstorm", caster, target, { slowed.casterId :: string })
							)
							for _, foe in others do
								local lostArc, absorbedArc = CombatRules.applyDamage(foe, arc)
								table.insert(events, {
									kind = "Damage",
									sourceId = caster.id,
									targetId = foe.id,
									amount = lostArc,
									absorbed = absorbedArc,
									reaction = "Thunderstorm",
								})
							end
						end
					end
				elseif effect.kind == "Shield" then
					local before = target.shield
					target.shield = math.min(BattleRules.ShieldCap, target.shield + effect.amount)
					if target.shield > 0 then
						target.shieldSchool, target.shieldCasterId = spell.school, caster.id -- P7
					end
					table.insert(
						events,
						{ kind = "ShieldGained", targetId = target.id, amount = target.shield - before }
					)
				elseif effect.kind == "Burn" then
					local perTurn = BattleRules.schoolDamage(kind, spell.school, scaled(effect.damagePerTurn, modifier))
					CombatRules.addBurn(target, perTurn, effect.turns, caster.id)
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = "Burn",
						amount = perTurn,
						turns = effect.turns,
					})
				elseif effect.kind == "Heal" then
					local second = secondWind(caster, spell, target)
					if second > 0 then
						table.insert(events, reactionEvent("SecondWind", caster, target, { target.id }))
					end
					local heal = scaled(effect.amount, empowered + second)
					local healed = math.min(heal, target.maxHealth - target.health)
					target.health += healed
					healedTotal += healed
					table.insert(events, {
						kind = "Healed",
						sourceId = caster.id,
						targetId = target.id,
						amount = healed,
						spellId = spell.id,
					})
					-- P7 Living Bastion: a Verdant heal on an ally holding a Glacier shield also thickens that shield
					-- (counted on the whole heal, so it works on full health too).
					if ReactionRules.livingBastion(caster :: any, spell, target :: any) then
						local before = target.shield
						local setter = target.shieldCasterId :: string
						target.shield = ReactionRules.bastionShield(target.shield, heal)
						table.insert(events, reactionEvent("LivingBastion", caster, target, { setter }))
						table.insert(
							events,
							{ kind = "ShieldGained", targetId = target.id, amount = target.shield - before }
						)
					end
				elseif effect.kind == "Freeze" then
					local took = CombatRules.freeze(battle, target)
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = "Freeze",
						amount = 0,
						turns = if took then 1 else 0,
					})
				elseif effect.kind == "Dispel" then
					-- G35: the target's shield and boost are broken (before the spell's damage, if listed first).
					local shield, charm = target.shield, target.charm
					target.shield, target.shieldSchool, target.shieldCasterId = 0, nil, nil
					target.charm = 0
					table.insert(events, { kind = "Dispelled", targetId = target.id, shield = shield, charm = charm })
				elseif effect.kind == "Cleanse" then
					-- P9: burns, weakness and a freeze that hasn't cost a turn yet; good effects stay.
					local burns, weakness = #target.burns, target.weakness
					local freeze = target.frozenRound ~= nil
						and target.frozenRound >= battle.round
						and target.frozenShown ~= target.frozenRound
					local delay = if target.delay and target.delay.untilRound >= battle.round
						then target.delay.amount
						else 0
					table.clear(target.burns)
					target.weakness = 0
					target.delay = nil -- G42
					if freeze then
						target.frozenRound = nil
					end
					table.insert(events, {
						kind = "Cleansed",
						sourceId = caster.id,
						targetId = target.id,
						burns = burns,
						weakness = weakness,
						freeze = freeze,
						delay = if delay > 0 then delay else nil,
					})
				elseif effect.kind == "Focus" then
					-- P14: holds this round and the next `rounds - 1`; a new one only extends it.
					target.focusedRound = math.max(target.focusedRound or 0, battle.round + effect.rounds - 1)
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = "Focused",
						amount = 0,
						turns = effect.rounds,
					})
				elseif effect.kind == "Evade" or effect.kind == "Deflect" then
					-- P6: holds this round and `rounds` more; a new one only extends it. Shrugged off (turns 0) while the
					-- target rests from its last ward.
					local resting = (target.wardRestRound or 0) >= battle.round
					if not resting then
						local untilRound = battle.round + effect.rounds
						if effect.kind == "Evade" then
							target.evadeRound = math.max(target.evadeRound or 0, untilRound)
						else
							target.deflectRound = math.max(target.deflectRound or 0, untilRound)
						end
					end
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = effect.kind,
						amount = 0,
						turns = if resting then 0 else effect.rounds + 1,
					})
				elseif effect.kind == "Haste" or effect.kind == "Delay" then
					-- G42: from next round (this round's order is already set); the newest of each kind replaces the last.
					local tempo = {
						amount = effect.amount,
						fromRound = battle.round + 1,
						untilRound = battle.round + effect.rounds,
						casterId = caster.id, -- P7b Thunderstorm
					}
					if effect.kind == "Haste" then
						target.haste = tempo
					else
						target.delay = tempo
					end
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = if effect.kind == "Haste" then "Hasted" else "Delayed",
						amount = effect.amount,
						turns = effect.rounds,
					})
				elseif effect.kind == "Interrupt" then
					-- P14: a player's shield that soaked the whole hit stops it (BattleRules.Interrupt.PlayerShieldBlocks).
					local blocked = held and target.kind == "Player" and BattleRules.Interrupt.PlayerShieldBlocks
					-- P14: Focused (Steady Roots) shrugs off one interrupt, then it's gone.
					if not blocked and target.focusedRound and target.focusedRound >= battle.round then
						blocked = true
						target.focusedRound = nil
						table.insert(
							events,
							{ kind = "StatusTick", targetId = target.id, status = "Focused", amount = 0 }
						)
					end
					local took = not blocked and CombatRules.interrupt(battle, target)
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = "Interrupt",
						amount = 0,
						turns = if took then 1 else 0,
					})
				elseif effect.kind == "Regen" then
					-- G41: one at a time; a new one replaces the current one only if it would heal more in all.
					local current = target.regen
					local second = secondWind(caster, spell, target) -- P7b
					local perTurn = scaled(effect.healPerTurn, second)
					if second > 0 then
						table.insert(events, reactionEvent("SecondWind", caster, target, { target.id }))
					end
					if not current or perTurn * effect.turns >= current.healPerTurn * current.turnsLeft then
						target.regen = { healPerTurn = perTurn, turnsLeft = effect.turns }
					end
					local now = target.regen :: Battle.Regen
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = "Regen",
						amount = now.healPerTurn,
						turns = now.turnsLeft,
					})
				elseif effect.kind == "Energy" then
					-- G39: never past the target's usual max.
					local s = scaling[target.id]
					local cap = if s then s.energyMax else BattleRules.Energy.Max
					local gained = math.max(0, math.min(effect.amount, cap - target.energy))
					target.energy += gained
					table.insert(events, { kind = "EnergyGained", targetId = target.id, amount = gained })
				elseif effect.kind == "Reflect" then
					-- G38: reflects don't add up; the bigger pool stays.
					target.reflect = math.max(target.reflect, effect.amount)
					table.insert(
						events,
						{ kind = "StatusApplied", targetId = target.id, status = "Reflect", amount = target.reflect }
					)
				elseif effect.kind == "Taunt" then
					-- G37: holds for the rest of this round and `rounds` more; a new taunt only ever extends it.
					target.tauntRound = math.max(target.tauntRound or 0, battle.round + effect.rounds)
					table.insert(events, {
						kind = "StatusApplied",
						targetId = target.id,
						status = "Taunt",
						amount = 0,
						turns = target.tauntRound - battle.round + 1,
					})
				elseif effect.kind == "Bond" then
					-- P5: never on the caster (a solo cast just keeps the spell's other effects); the newest bond stays.
					if target ~= caster then
						target.bond = {
							casterId = caster.id,
							percent = effect.percent,
							untilRound = battle.round + effect.rounds,
						}
						table.insert(events, {
							kind = "StatusApplied",
							targetId = target.id,
							status = "Bond",
							amount = effect.percent,
							turns = effect.rounds + 1,
						})
					end
				elseif effect.kind == "Trap" then
					-- G36: marks don't stack; the bigger one stays. List it after Damage so it isn't used at once.
					target.mark = math.max(target.mark, effect.percent)
					table.insert(
						events,
						{ kind = "StatusApplied", targetId = target.id, status = "Mark", amount = effect.percent }
					)
				elseif effect.kind == "Charm" or effect.kind == "Weaken" then
					local status: CombatTypes.StatusKind = if effect.kind == "Charm" then "Charm" else "Weakness"
					if effect.kind == "Charm" then
						target.charm = math.max(target.charm, effect.percent)
					else
						target.weakness = math.max(target.weakness, effect.percent)
					end
					table.insert(
						events,
						{ kind = "StatusApplied", targetId = target.id, status = status, amount = effect.percent }
					)
				end
			end
		end
		-- P6: a Zephyr spell that landed builds Momentum, up to the cap.
		if spell.momentum and caster.kind == "Player" and caster.momentum < BattleRules.Momentum.Max then
			caster.momentum = math.min(BattleRules.Momentum.Max, caster.momentum + spell.momentum)
			table.insert(
				events,
				{ kind = "StatusApplied", targetId = caster.id, status = "Momentum", amount = caster.momentum }
			)
		end
		-- P5: Verdant healing that actually restored health gives Vitality charges, up to the cap.
		local school = SchoolConfig.ById[spell.school]
		local resource = school and school.resource
		if resource and resource.id == "Vitality" and healedTotal > 0 then
			local rules = BattleRules.Vitality
			local gained = math.min(rules.Max - caster.vitality, math.floor(healedTotal / rules.HealPerCharge))
			if gained > 0 then
				caster.vitality += gained
				table.insert(events, {
					kind = "StatusApplied",
					targetId = caster.id,
					status = "Vitality",
					amount = caster.vitality,
				})
			end
		end
		return events
	end

	local function endRound(battle: Battle): { PresentationEvent }
		local events: { PresentationEvent } = {}
		for _, p in battle.order do
			local i = 1
			while i <= #p.burns and p.health > 0 and (p.kind ~= "Player" or p.connected) do -- paused while away
				local burn = p.burns[i]
				table.insert(
					events,
					{ kind = "StatusTick", targetId = p.id, status = "Burn", amount = burn.damagePerTurn }
				)
				local lost, absorbed = CombatRules.applyDamage(p, burn.damagePerTurn)
				table.insert(events, { kind = "Damage", targetId = p.id, amount = lost, absorbed = absorbed })
				burn.turnsLeft -= 1
				if burn.turnsLeft <= 0 then
					table.remove(p.burns, i)
				else
					i += 1
				end
			end
			-- G41: regeneration heals after the burns (a burn that fells someone isn't undone), up to max health.
			local regen = p.regen
			if regen and p.health > 0 and (p.kind ~= "Player" or p.connected) then
				table.insert(
					events,
					{ kind = "StatusTick", targetId = p.id, status = "Regen", amount = regen.healPerTurn }
				)
				local healed = math.min(regen.healPerTurn, p.maxHealth - p.health)
				p.health += healed
				table.insert(events, { kind = "Healed", targetId = p.id, amount = healed })
				regen.turnsLeft -= 1
				if regen.turnsLeft <= 0 then
					p.regen = nil
				end
			end
		end
		return events
	end

	local function chooseEnemyActions(battle: Battle, enemy: Participant)
		local s = scaling[enemy.id]
		return EnemyAI.plan(battle, enemy, if s then s.actions else 1)
	end

	local function cardCost(spellId: string): number
		local spell = SpellConfig.ById[spellId]
		return if spell then spell.cost else math.huge
	end

	return {
		setup = setup,
		startRound = startRound,
		join = join, -- P12
		checkCast = checkCast,
		chooseEnemyActions = chooseEnemyActions,
		resolveCast = resolveCast,
		resolveRelease = resolveRelease, -- P9
		orderActions = Initiative.order, -- P9: player-first until initiative is switched on
		actionSpeed = Initiative.actionSpeed, -- G42
		initiativeOn = function(battle: Battle): boolean
			return Initiative.enabled(battle)
		end,
		endRound = endRound,
		cardCost = cardCost,
	}
end

return table.freeze(CombatRules)
