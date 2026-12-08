--!strict
-- Action order (P9). Owner: G. Decides the order a round's actions resolve in.
--
-- Today initiative is OFF (BattleRules.Initiative.Enabled): every player acts before every enemy, in turn order, as the
-- combat has always played. The scoring below is the planned design, kept here so it can be prototyped and balanced on
-- its own (tests and the balance sim can switch it on) before it goes live:
--   score = the spell's casting priority + the caster's modifier + its statuses' modifiers
--   - Casting priority (Initiative.spellPriority): a spell's own `priority`, else by what it does: defensive spells and
--     interrupts are quick, powerful offensive summons and charged attacks are slow.
--   - Character modifier: `initiative` on the participant (G42: an enemy kind's `Initiative`; gear later).
--   - Status modifiers (Initiative.statusModifier, G42): Haste adds, Delay takes away (Zephyr's spells, P6).
-- Higher scores go first; ties keep the order without initiative (players first, then turn order, then each one's
-- action order), so the result is always deterministic and needs no random roll.

local Battle = require("../Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant
type ServerAction = Battle.ServerAction
export type Entry = { actor: Participant, action: ServerAction }

local Initiative = {}

local QUICK: { [string]: boolean } = {
	Shield = true,
	Heal = true,
	Cleanse = true,
	Interrupt = true,
	Taunt = true,
	Reflect = true,
}

-- A spell's casting priority: its own `priority`, else +1 for defensive spells and interrupts, -1 for powerful
-- offensive spells (cost 4 or more) and charged attacks, 0 for the rest.
function Initiative.spellPriority(spell: SpellConfig.Spell): number
	if spell.priority then
		return spell.priority
	end
	for _, effect in spell.effects do
		if QUICK[effect.kind] then
			return BattleRules.Initiative.Quick
		end
	end
	if spell.charge or spell.cost >= BattleRules.Initiative.SlowCost then
		return BattleRules.Initiative.Slow
	end
	return 0
end

-- G42: Haste and Delay holding this round (Zephyr, P6).
function Initiative.statusModifier(battle: Battle, actor: Participant): number
	local total = 0
	local haste, delay = actor.haste, actor.delay
	if haste and haste.fromRound <= battle.round and battle.round <= haste.untilRound then
		total += haste.amount
	end
	if delay and delay.fromRound <= battle.round and battle.round <= delay.untilRound then
		total -= delay.amount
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

function Initiative.score(battle: Battle, actor: Participant, action: ServerAction): number
	local spell = spellOf(actor, action)
	local priority = if spell then Initiative.spellPriority(spell) else 0
	return priority + (actor.initiative or 0) + Initiative.statusModifier(battle, actor)
end

-- Whether this battle orders by initiative: `enabled` (tests), else the battle's own switch (G42: an encounter or the
-- sim opts in), else BattleRules.Initiative.Enabled.
function Initiative.enabled(battle: Battle, enabled: boolean?): boolean
	if enabled ~= nil then
		return enabled
	elseif battle.initiative ~= nil then
		return battle.initiative
	end
	return BattleRules.Initiative.Enabled
end

-- G42: an action's score for its telegraph, when the battle orders by initiative.
function Initiative.actionSpeed(battle: Battle, actor: Participant, action: ServerAction): number?
	return if Initiative.enabled(battle) then Initiative.score(battle, actor, action) else nil
end

-- This round's actions in the order they resolve. On when `enabled` says so (tests), else when the battle says so
-- (G42: an encounter or the sim opts in), else BattleRules.Initiative.Enabled.
function Initiative.order(battle: Battle, enabled: boolean?): { Entry }
	local entries = Battle.defaultOrder(battle)
	if not Initiative.enabled(battle, enabled) then
		return entries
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
