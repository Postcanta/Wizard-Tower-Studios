--!strict
-- Round and balance rules for the prototype battle (G00). Owner: G. Tunable numbers only.
-- How they apply (T10/G10 implement this):
--   Round start: every participant gains Energy.PerRound (round 1 starts at Energy.Start), capped at Energy.Max,
--     and players draw back up to HandSize. An empty deck reshuffles the discard pile into the deck.
--   Planning: each participant picks one card and a target, or passes. Planning ends at PlanningSeconds or when
--     everyone has acted. No choice = pass. Unspent energy carries over.
--   Resolve: players in slot order, then enemies in slot order. A participant defeated earlier in the round does
--     not act. Casting spends the cost and discards the card. Damage hits shield first, then health.
--     Shields stack up to ShieldCap. Each Burn is tracked separately, up to MaxBurnsPerTarget per caster on a target
--     (G25; a new one past the limit replaces that caster's burn with the fewest turns left).
--   EndRound: burns tick in the order they were applied, then lose a turn. If every enemy is at 0 health: Victory.
--     If every player is at 0: Defeat. If MaxRounds has passed: Defeat.
-- Defeated players stay in the battle at 0 health and can't act; teammates can still win.
-- Disconnected players can't be attacked: enemies pick only connected players, spells aimed at them find another
--   target, and their burns pause until they return. If no connected player is left standing, it's a Defeat.

local BattleRules = {}

BattleRules.Player = table.freeze({
	MaxHealth = 700,
	HandSize = 5,
	CopiesPerSpell = 2, -- prototype deck: 2 of each of the six spells = 12 cards
})

BattleRules.Energy = table.freeze({
	Start = 2,
	PerRound = 2,
	Max = 8,
})

BattleRules.PlanningSeconds = 30
BattleRules.MaxRounds = 20
BattleRules.ShieldCap = 300
BattleRules.MaxBurnsPerTarget = 3 -- per caster (G25)
BattleRules.MaxPlayers = 2

-- The prototype's single enemy. It scales with the number of players at battle start: more health, and one
-- action per player each round. Its energy gain, energy cap and hand size are multiplied by the player count too.
-- The enemy picks its targets each action, so it can spread or focus attacks (G10's AI decides).
BattleRules.Enemy = table.freeze({
	Id = "hollow_sentinel",
	DisplayName = "Hollow Sentinel",
	BaseHealth = 850,
	HealthPerExtraPlayer = 250,
	HandSize = 4,
	-- Enemy deck: spell id -> copies per player in the battle.
	Deck = table.freeze({
		ember_cinder_bolt = 3,
		tempest_static_strike = 3,
		glacier_frost_lance = 2,
		glacier_crystal_barrier = 2,
	}),
})

function BattleRules.enemyHealth(playerCount: number): number
	local extra = math.max(0, playerCount - 1)
	return BattleRules.Enemy.BaseHealth + extra * BattleRules.Enemy.HealthPerExtraPlayer
end

-- Number of spells the enemy may cast per round (and the multiplier for its energy, hand and deck).
function BattleRules.enemyActions(playerCount: number): number
	return math.max(1, playerCount)
end

return table.freeze(BattleRules)
