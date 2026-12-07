--!strict
-- Balance simulator: plays whole battles through the real engine (Battle, T10 + CombatRules, G10) with simple
-- bot players, and reports win rates and battle length. Use it after changing SpellConfig or BattleRules.
-- Bot players: shield up when below half health and unshielded; otherwise cast the strongest damage spell they
-- can afford at the first enemy (spells that hit every enemy count once per enemy), but pass to save energy when a
-- much stronger spell that hits every enemy is one round away.

local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local EnemyAI = require("@game/ServerScriptService/Server/Gameplay/EnemyAI")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Battle = Battle.Battle
type Participant = Battle.Participant

export type Stats = {
	battles: number,
	wins: number,
	winRate: number,
	averageRounds: number,
	shortest: number,
	longest: number,
	timeouts: number, -- lost because the round limit ran out
}

-- Park-Miller generator so results depend only on the seed.
local function seededRng(seed: number): (number, number) -> number
	local state = seed % 2147483646 + 1
	return function(min: number, max: number): number
		state = (state * 48271) % 2147483647
		return min + state % (max - min + 1)
	end
end

local SHIELD_FIRST = 1e6 -- a shield's value when hurt starts here, above any damage

local function botRequest(battle: Battle, p: Participant): any
	local hurt = p.health < p.maxHealth / 2 and p.shield == 0
	local foes = Battle.living(battle, "Enemies")
	local allies = Battle.living(battle, "Players")
	-- What a card is worth now: its damage (times every enemy for spells that hit them all), or a shield when hurt
	-- (a team shield counts once per ally, G27). Shields when hurt always beat damage.
	local function value(spell: SpellConfig.Spell): number
		if spell.targeting == "SingleAlly" or spell.targeting == "AllAllies" then
			if not hurt then
				return 0
			end
			local amount = 0
			for _, effect in spell.effects do
				if effect.kind == "Shield" or effect.kind == "Heal" then -- heals (G29) count like shields
					amount += effect.amount
				end
			end
			return SHIELD_FIRST + amount * (if spell.targeting == "AllAllies" then #allies else 1) / spell.cost
		end
		local damage = EnemyAI.averageDamage(spell)
		return if spell.targeting == "AllEnemies" then damage * #foes else damage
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
	-- Like a player: skip a weak card this round to afford a spell that hits every enemy next round.
	if not best or (bestValue < SHIELD_FIRST and saveFor > bestValue * 1.6) then
		return { kind = "Pass", battleId = battle.id, round = battle.round }
	end
	local spell = SpellConfig.ById[best.spellId]
	local ally = spell.targeting == "SingleAlly" or spell.targeting == "AllAllies"
	local targetId = if ally then p.id else foes[1].id
	return { kind = "Cast", battleId = battle.id, round = battle.round, cardId = best.cardId, targetId = targetId }
end

local function playOne(
	playerCount: number,
	rng: (number, number) -> number,
	deck: { [string]: number }?,
	encounterId: string?,
	level: number?
): (boolean, number, boolean)
	local now = 0
	local players = {}
	for i = 1, playerCount do
		local growth = level or 1 -- G26: level growth, as ProgressHub.loadout gives it (no equipment)
		table.insert(players, {
			id = `P{i}`,
			displayName = `Bot {i}`,
			loadout = {
				deck = deck,
				bonusHealth = ProgressionConfig.levelHealth(growth),
				bonusEnergy = ProgressionConfig.levelEnergy(growth),
			},
		})
	end
	local noop = function() end
	local battle = Battle.new({
		battleId = "sim",
		players = players,
		enemies = if encounterId
			then BattleHub.encounterEnemies(encounterId, playerCount) :: any
			else { { id = "E1", displayName = "Hollow Sentinel" } },
		rules = CombatRules.new(),
		callbacks = { snapshot = noop, hand = noop, presentation = noop } :: any,
		clock = function()
			return now
		end,
		rng = rng,
	})
	Battle.start(battle)
	while battle.phase == "Planning" do
		for _, p in battle.order do
			if battle.phase == "Planning" and p.kind == "Player" and p.health > 0 and #p.actions == 0 then
				now += 1
				local reason = Battle.submit(battle, p.id, botRequest(battle, p))
				assert(reason == nil, `bot request refused: {reason}`)
			end
		end
	end
	local won = battle.outcome == "Victory"
	local timedOut = not won and #Battle.living(battle, "Players") > 0
	return won, battle.round, timedOut
end

local BalanceSim = {}

-- `deck` (spell id -> copies) is every bot's deck; nil: the prototype deck (2 of each spell). `encounterId`: the
-- enemies (BattleRules.Encounters); nil: the Hollow Sentinel. `level`: the bots' level for growth (G26); nil: 1.
function BalanceSim.run(
	playerCount: number,
	battles: number,
	seed: number,
	deck: { [string]: number }?,
	encounterId: string?,
	level: number?
): Stats
	local rng = seededRng(seed)
	local wins, totalRounds, shortest, longest, timeouts = 0, 0, math.huge, 0, 0
	for _ = 1, battles do
		local won, rounds, timedOut = playOne(playerCount, rng, deck, encounterId, level)
		wins += if won then 1 else 0
		timeouts += if timedOut then 1 else 0
		totalRounds += rounds
		shortest = math.min(shortest, rounds)
		longest = math.max(longest, rounds)
	end
	return {
		battles = battles,
		wins = wins,
		winRate = wins / battles,
		averageRounds = totalRounds / battles,
		shortest = shortest,
		longest = longest,
		timeouts = timeouts,
	}
end

return BalanceSim
