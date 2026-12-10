--!strict
-- Enemy AI (G10). Owner: G. Plans an enemy's actions for the round from its hand and energy.
-- Simple and readable on purpose:
--   1. Hurt (below half health) and unshielded: shield itself if it can.
--   2. Otherwise cast the strongest damage spell it can afford, at a player: a taunting one (G37); else one this hit
--      would likely finish (P9); else usually the weakest one (health + shield), sometimes a random one so it doesn't
--      feel robotic. It steers clear of reflecting players (G38) while anyone else can be hit, and counts the damage
--      it has already planned this round, so a second attack doesn't land on someone the first one finishes.
--   3. Nothing affordable: pass (saving energy for next round).
-- It plans every action up front, spending energy and cards in its head, so it never plans what it can't pay for.

local Battle = require("../Combat/Battle")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant
type ServerAction = Battle.ServerAction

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

-- P9: what a player can still take this round: health and shield, less what this plan already aims at them.
local function left(p: Participant, planned: { [string]: number }): number
	return p.health + p.shield - (planned[p.id] or 0)
end

local function pickTarget(
	battle: Battle,
	players: { Participant },
	damage: number,
	planned: { [string]: number }
): Participant
	-- G37: a taunting player draws every single-target attack (CombatRules enforces it again when the spell lands).
	local taunting = Battle.taunting(battle, "Players")
	if #taunting > 0 then
		return taunting[1]
	end
	-- P9: players this plan hasn't already finished, and among them, not reflecting (or P6: veiled or deflecting) ones
	-- while there's anyone else.
	local candidates: { Participant } = {}
	for _, p in players do
		if left(p, planned) > 0 then
			table.insert(candidates, p)
		end
	end
	if #candidates == 0 then
		candidates = players
	end
	local open: { Participant } = {}
	for _, p in candidates do
		local warded = (p.evadeRound or 0) >= battle.round or (p.deflectRound or 0) >= battle.round -- P6
		if p.reflect <= 0 and not warded then
			table.insert(open, p)
		end
	end
	if #open > 0 then
		candidates = open
	end
	-- P9: finish someone this hit would likely bring down (the one with least left).
	local lethal: Participant? = nil
	for _, p in candidates do
		if left(p, planned) <= damage and (not lethal or left(p, planned) < left(lethal, planned)) then
			lethal = p
		end
	end
	if lethal then
		return lethal
	end
	if Battle.randomInt(battle, 1, 100) <= EnemyAI.FocusWeakestChance * 100 then
		local weakest = candidates[1]
		for _, p in candidates do
			if left(p, planned) < left(weakest, planned) then
				weakest = p
			end
		end
		return weakest
	end
	return candidates[Battle.randomInt(battle, 1, #candidates)]
end

-- Returns up to `actions` intents for this round.
function EnemyAI.plan(battle: Battle, enemy: Participant, actions: number): { ServerAction }
	local energy = enemy.energy
	local shielded = enemy.shield > 0
	local used: { [string]: boolean } = {}
	local plan: { ServerAction } = {}
	local planned: { [string]: number } = {} -- P9: damage already aimed at each player this round

	-- P9: a charged spell due this round goes off first, as one of its actions.
	if enemy.charging and enemy.charging.round <= battle.round and actions > 0 then
		table.insert(plan, { kind = "Release", battleId = battle.id, round = battle.round })
		actions -= 1
	end
	-- P9: a Colossus: Vulnerable, it does nothing; guarding, it only shields (or lets its storm loose).
	local kind = BattleRules.Enemies[enemy.enemyKind or ""]
	local vulnerable = kind and kind.Storm and enemy.vulnerableRound and enemy.vulnerableRound >= battle.round
	local guarding = BattleRules.stanceOf(kind, battle.round) == "Guard"
	local stormSpell = kind and kind.Storm and kind.Storm.spell
	local scripted = kind ~= nil and kind.Script ~= nil -- P10c: casts whatever its script put in its hand
	if vulnerable then
		actions = 0
	end
	for _ = 1, actions do
		local players = Battle.targetable(battle, "Players") -- never a disconnected player
		if #players == 0 then
			break
		end
		local hurt = enemy.health < enemy.maxHealth / 2 and not shielded
		local bestCard: Battle.Card?, bestValue = nil, 0
		for _, card in enemy.hand do
			local spell = SpellConfig.ById[card.spellId]
			-- P9: one charge at a time.
			if not used[card.cardId] and spell and spell.cost <= energy and not (spell.charge and enemy.charging) then
				local value = EnemyAI.averageDamage(spell)
				for _, effect in spell.effects do
					if effect.kind == "Weaken" then
						value += effect.percent * 2 -- P9: a hexed player hits softer next time
					end
				end
				if scripted then
					value = 1
				elseif spell.targeting == "SingleAlly" then
					value = if hurt or (guarding and not shielded) then math.huge else 0
				elseif spell.id == stormSpell then
					value = math.huge -- P9: the storm goes first
				elseif guarding then
					value = 0 -- P9: no attacks while guarding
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
		local targetId = enemy.id
		if spell.targeting ~= "SingleAlly" then
			local damage = EnemyAI.averageDamage(spell)
			targetId = pickTarget(battle, players, damage, planned).id
			planned[targetId] = (planned[targetId] or 0) + damage
		end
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
