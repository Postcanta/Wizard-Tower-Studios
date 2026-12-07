--!strict
-- Rough balance simulator for G00 tuning. NOT the real combat engine (that is T10/G10): it follows the rules in
-- BattleRules.luau closely enough to estimate win rates and battle length with simple bots on both sides.

local BattleRules = require("../../src/shared/Spells/BattleRules")
local SpellConfig = require("../../src/shared/Spells/SpellConfig")

type Spell = SpellConfig.Spell

type Burn = { damagePerTurn: number, turns: number }
type Unit = {
	isEnemy: boolean,
	health: number,
	maxHealth: number,
	shield: number,
	burns: { Burn },
	energy: number,
	deck: { string },
	hand: { string },
	discard: { string },
	handSize: number,
	scale: number, -- enemy: number of players (actions, energy, hand and deck multiplier)
}

export type Stats = {
	battles: number,
	wins: number,
	winRate: number,
	averageRounds: number,
	shortest: number,
	longest: number,
	timeouts: number,
}

local function shuffle(list: { string })
	for i = #list, 2, -1 do
		local j = math.random(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function draw(unit: Unit)
	while #unit.hand < unit.handSize do
		if #unit.deck == 0 then
			if #unit.discard == 0 then
				return
			end
			unit.deck, unit.discard = unit.discard, {}
			shuffle(unit.deck)
		end
		table.insert(unit.hand, table.remove(unit.deck) :: string)
	end
end

local function newUnit(
	isEnemy: boolean,
	health: number,
	deckSpec: { [string]: number },
	handSize: number,
	scale: number
): Unit
	local deck = {}
	for spellId, copies in deckSpec do
		for _ = 1, copies * scale do
			table.insert(deck, spellId)
		end
	end
	table.sort(deck) -- stable order before the seeded shuffle
	shuffle(deck)
	return {
		isEnemy = isEnemy,
		health = health,
		maxHealth = health,
		shield = 0,
		burns = {},
		energy = 0,
		deck = deck,
		hand = {},
		discard = {},
		handSize = handSize * scale,
		scale = scale,
	}
end

local function alive(units: { Unit }): { Unit }
	local result = {}
	for _, unit in units do
		if unit.health > 0 then
			table.insert(result, unit)
		end
	end
	return result
end

local function damage(target: Unit, amount: number)
	local absorbed = math.min(target.shield, amount)
	target.shield -= absorbed
	target.health = math.max(0, target.health - (amount - absorbed))
end

local function averageDamage(spell: Spell): number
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

-- Bot: shield up when hurt and unshielded, otherwise cast the strongest damage spell it can afford.
local function chooseCard(unit: Unit): number?
	local best: number?, bestValue = nil, 0
	for index, spellId in unit.hand do
		local spell = SpellConfig.ById[spellId]
		if spell.cost <= unit.energy then
			local value = averageDamage(spell)
			if spell.targeting == "SingleAlly" then
				value = if unit.health < unit.maxHealth * 0.5 and unit.shield == 0 then 10_000 else 0
			end
			if value > bestValue then
				best, bestValue = index, value
			end
		end
	end
	return best
end

local function cast(caster: Unit, spell: Spell, foes: { Unit })
	local targets: { Unit }
	if spell.targeting == "SingleAlly" then
		targets = { caster }
	elseif spell.targeting == "AllEnemies" then
		targets = foes
	else
		targets = { foes[math.random(1, #foes)] }
	end
	for _, target in targets do
		for _, effect in spell.effects do
			if effect.kind == "Damage" then
				damage(target, math.random(effect.min, effect.max))
			elseif effect.kind == "Shield" then
				target.shield = math.min(BattleRules.ShieldCap, target.shield + effect.amount)
			elseif effect.kind == "Burn" then
				if #target.burns >= BattleRules.MaxBurnsPerTarget then
					table.sort(target.burns, function(a, b)
						return a.turns < b.turns
					end)
					table.remove(target.burns, 1)
				end
				table.insert(target.burns, { damagePerTurn = effect.damagePerTurn, turns = effect.turns })
			end
		end
	end
end

-- Returns (playersWon, rounds).
local function battle(playerCount: number): (boolean, number)
	local playerDeck = {}
	for _, spell in SpellConfig.All do
		playerDeck[spell.id] = BattleRules.Player.CopiesPerSpell
	end
	local players = {}
	for _ = 1, playerCount do
		table.insert(players, newUnit(false, BattleRules.Player.MaxHealth, playerDeck, BattleRules.Player.HandSize, 1))
	end
	local enemy = newUnit(
		true,
		BattleRules.enemyHealth(playerCount),
		BattleRules.Enemy.Deck :: any,
		BattleRules.Enemy.HandSize,
		BattleRules.enemyActions(playerCount)
	)
	local everyone = table.clone(players)
	table.insert(everyone, enemy)

	for round = 1, BattleRules.MaxRounds do
		for _, unit in everyone do
			local gain = if round == 1 then BattleRules.Energy.Start else BattleRules.Energy.PerRound
			unit.energy = math.min(BattleRules.Energy.Max * unit.scale, unit.energy + gain * unit.scale)
			draw(unit)
		end
		-- Players in slot order, then the enemy.
		for _, unit in everyone do
			for _ = 1, unit.scale do
				local foes = alive(if unit.isEnemy then players else { enemy })
				if unit.health <= 0 or #foes == 0 then
					break
				end
				local index = chooseCard(unit)
				if index then
					local spellId = table.remove(unit.hand, index) :: string
					local spell = SpellConfig.ById[spellId]
					unit.energy -= spell.cost
					table.insert(unit.discard, spellId)
					cast(unit, spell, foes)
				end
			end
		end
		for _, unit in everyone do
			for i = #unit.burns, 1, -1 do
				local burn = unit.burns[i]
				damage(unit, burn.damagePerTurn)
				burn.turns -= 1
				if burn.turns <= 0 then
					table.remove(unit.burns, i)
				end
			end
		end
		if enemy.health <= 0 then
			return true, round
		end
		if #alive(players) == 0 then
			return false, round
		end
	end
	return false, BattleRules.MaxRounds + 1
end

local BalanceSim = {}

function BalanceSim.run(playerCount: number, battles: number, seed: number): Stats
	math.randomseed(seed)
	local wins, totalRounds, shortest, longest, timeouts = 0, 0, math.huge, 0, 0
	for _ = 1, battles do
		local won, rounds = battle(playerCount)
		if won then
			wins += 1
		end
		if rounds > BattleRules.MaxRounds then
			timeouts += 1
			rounds = BattleRules.MaxRounds
		end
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
