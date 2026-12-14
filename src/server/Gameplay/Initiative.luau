--!strict
-- Action order (P9, G42). Owner: G. Decides the order a round's actions resolve in.
--
-- Legacy order (live): every player acts before every enemy, in turn order (P14: except an enemy interrupt, which goes
-- right after players' quick spells). Initiative order is the long-term
-- architecture, behind a development flag until it is validated (BattleRules.Initiative):
--   score = casting priority + combatant modifier + status modifiers (+ PlayerBonus for players)
--   - Casting priority: the enemy kind's own priority for that spell (EnemyKind.Priorities), else SpellSpeed.of:
--     the spell's `priority`, else defensive spells and interrupts are quick, heavy summons and charged attacks slow.
--   - Combatant modifier: `initiative` on the participant (an enemy kind's `Initiative`; gear later).
--   - Status modifiers: Haste adds, Delay takes away, and Momentum (PriorityAt or more) adds (Zephyr, P6).
--   - PlayerBonus keeps most of the player advantage the legacy order gave.
-- Higher scores go first. Ties keep the legacy order (players first, then turn order, then each one's action order),
-- so the order is always deterministic and needs no roll: no action is ever duplicated, dropped or pushed past the
-- round.

local Battle = require("../Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SpellSpeed = require("@game/ReplicatedStorage/Shared/Spells/SpellSpeed")

type Battle = Battle.Battle
type Participant = Battle.Participant
type ServerAction = Battle.ServerAction
export type Entry = { actor: Participant, action: ServerAction }

local Initiative = {}

Initiative.spellPriority = SpellSpeed.of

-- Haste and Delay holding this round.
function Initiative.statusModifier(battle: Battle, actor: Participant): number
	local total = 0
	local haste, delay = actor.haste, actor.delay
	if haste and haste.fromRound <= battle.round and battle.round <= haste.untilRound then
		total += haste.amount
	end
	if delay and delay.fromRound <= battle.round and battle.round <= delay.untilRound then
		total -= delay.amount
	end
	-- P6: a Zephyr riding its Momentum.
	local momentum = BattleRules.Momentum
	if actor.momentum >= momentum.PriorityAt then
		total += momentum.Priority
	end
	return total
end

local function spellOf(actor: Participant, action: ServerAction): SpellConfig.Spell?
	if action.kind == "Cast" then
		for _, card in actor.hand do
			if card.cardId == action.cardId then
				return SpellConfig.ById[card.spellId]
			end
		end
	elseif action.kind == "Release" and actor.charging then
		return SpellConfig.ById[actor.charging.spellId]
	end
	return nil
end

-- The casting priority of `spell` for `actor`: its enemy kind's own priority for it, else the spell's.
function Initiative.castingPriority(actor: Participant, spell: SpellConfig.Spell): number
	local kind = if actor.kind == "Enemy" then BattleRules.Enemies[actor.enemyKind or BattleRules.Enemy.Id] else nil
	local own = kind and kind.Priorities and kind.Priorities[spell.id]
	return if own then own else SpellSpeed.of(spell)
end

function Initiative.score(battle: Battle, actor: Participant, action: ServerAction): number
	local spell = spellOf(actor, action)
	local priority = if spell then Initiative.castingPriority(actor, spell) else 0
	local bonus = if actor.kind == "Player" then BattleRules.Initiative.PlayerBonus else 0
	return priority + (actor.initiative or 0) + Initiative.statusModifier(battle, actor) + bonus
end

-- Whether this battle is ordered by initiative: `enabled` (tests), else the battle's own switch (the development
-- flag, the sim), else BattleRules.Initiative.Enabled.
function Initiative.enabled(battle: Battle, enabled: boolean?): boolean
	if enabled ~= nil then
		return enabled
	elseif battle.initiative ~= nil then
		return battle.initiative
	end
	return BattleRules.Initiative.Enabled
end

-- An action's score for telegraphs and the projected order, when the battle is ordered by initiative.
function Initiative.actionSpeed(battle: Battle, actor: Participant, action: ServerAction): number?
	return if Initiative.enabled(battle) then Initiative.score(battle, actor, action) else nil
end

-- P14: the legacy order with its one exception: an enemy action quick enough to interrupt (casting priority
-- BattleRules.Interrupt.Priority or more) goes right after players' quick spells and before everything else, the same
-- place initiative order gives it. Rounds without one keep the legacy order untouched.
local function legacyOrder(entries: { Entry }): { Entry }
	local early: { Entry } = {}
	for _, entry in entries do
		local spell = if entry.actor.kind == "Enemy" then spellOf(entry.actor, entry.action) else nil
		if spell and Initiative.castingPriority(entry.actor, spell) >= BattleRules.Interrupt.Priority then
			table.insert(early, entry)
		end
	end
	if #early == 0 then
		return entries
	end
	local quick: { Entry } = {}
	local rest: { Entry } = {}
	for _, entry in entries do
		if not table.find(early, entry) then
			local spell = if entry.actor.kind == "Player" then spellOf(entry.actor, entry.action) else nil
			table.insert(if spell and SpellSpeed.of(spell) > 0 then quick else rest, entry)
		end
	end
	local result = table.clone(quick)
	table.move(early, 1, #early, #result + 1, result)
	table.move(rest, 1, #rest, #result + 1, result)
	return result
end

-- This round's actions (those chosen so far) in the order they resolve.
function Initiative.order(battle: Battle, enabled: boolean?): { Entry }
	local entries = Battle.defaultOrder(battle)
	if not Initiative.enabled(battle, enabled) then
		return legacyOrder(entries)
	end
	local keyed = {}
	for i, entry in entries do
		table.insert(keyed, { entry = entry, index = i, score = Initiative.score(battle, entry.actor, entry.action) })
	end
	table.sort(keyed, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.index < b.index
	end)
	local result = {}
	for _, k in keyed do
		table.insert(result, k.entry)
	end
	return result
end

return table.freeze(Initiative)
