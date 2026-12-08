--!strict
-- Enemy AI (G10). Owner: G. Plans an enemy's actions for the round from its hand and energy.
-- Simple and readable on purpose:
--   1. Hurt (below half health) and unshielded: shield itself if it can.
--   2. Otherwise cast the strongest damage spell it can afford, at a player: a taunting one (G37), else usually the weakest one
--      (health + shield), sometimes a random one so it doesn't feel robotic.
--   3. Nothing affordable: pass (saving energy for next round).
-- It plans every action up front, spending energy and cards in its head, so it never plans what it can't pay for.

local Battle = require("../Combat/Battle")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant
type ActionIntent = CombatTypes.ActionIntent

local EnemyAI = {}

EnemyAI.FocusWeakestChance = 0.6 -- otherwise picks a random living, connected player

function EnemyAI.averageDamage(spell: SpellConfig.Spell): number
	local total = 0
	for _, effect in spell.effects do
		if effect.kind == "Damage" then
			total += (effect.min + effect.max) / 2
		elseif effect.kind == "Burn" then
			total += effect.damagePerTurn * effect.turns
		end
	end
	return total
end

local function pickTarget(battle: Battle, players: { Participant }): Participant
	-- G37: a taunting player draws every single-target attack (CombatRules enforces it again when the spell lands).
	local taunting = Battle.taunting(battle, "Players")
	if #taunting > 0 then
		return taunting[1]
	end
	if Battle.randomInt(battle, 1, 100) <= EnemyAI.FocusWeakestChance * 100 then
		local weakest = players[1]
		for _, p in players do
			if p.health + p.shield < weakest.health + weakest.shield then
				weakest = p
			end
		end
		return weakest
	end
	return players[Battle.randomInt(battle, 1, #players)]
end

-- Returns up to `actions` intents for this round.
function EnemyAI.plan(battle: Battle, enemy: Participant, actions: number): { ActionIntent }
	local energy = enemy.energy
	local shielded = enemy.shield > 0
	local used: { [string]: boolean } = {}
	local plan: { ActionIntent } = {}

	for _ = 1, actions do
		local players = Battle.targetable(battle, "Players") -- never a disconnected player
		if #players == 0 then
			break
		end
		local hurt = enemy.health < enemy.maxHealth / 2 and not shielded
		local bestCard: Battle.Card?, bestValue = nil, 0
		for _, card in enemy.hand do
			local spell = SpellConfig.ById[card.spellId]
			if not used[card.cardId] and spell and spell.cost <= energy then
				local value = EnemyAI.averageDamage(spell)
				if spell.targeting == "SingleAlly" then
					value = if hurt then math.huge else 0
				end
				if value > bestValue then
					bestCard, bestValue = card, value
				end
			end
		end
		if not bestCard then
			break
		end
		local spell = SpellConfig.ById[bestCard.spellId]
		used[bestCard.cardId] = true
		energy -= spell.cost
		local targetId = if spell.targeting == "SingleAlly" then enemy.id else pickTarget(battle, players).id
		if spell.targeting == "SingleAlly" then
			shielded = true
		end
		table.insert(plan, {
			kind = "Cast",
			battleId = battle.id,
			round = battle.round,
			cardId = bestCard.cardId,
			targetId = targetId,
		})
	end

	if #plan == 0 then
		table.insert(plan, { kind = "Pass", battleId = battle.id, round = battle.round })
	end
	return plan
end

return table.freeze(EnemyAI)
