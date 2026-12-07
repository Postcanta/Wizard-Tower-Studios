--!strict
-- Prints balance estimates: `lune run tests/balance/report`. Use when tuning SpellConfig or BattleRules.
local GameShim = require("../lib/GameShim")
GameShim.build()
local BalanceSim = require("./BalanceSim")

for playerCount = 1, 2 do
	local s = BalanceSim.run(playerCount, 5000, 1234)
	print(
		string.format(
			"%d player(s): win %.0f%%, rounds avg %.1f (min %d, max %d), timeouts %d of %d",
			playerCount,
			s.winRate * 100,
			s.averageRounds,
			s.shortest,
			s.longest,
			s.timeouts,
			s.battles
		)
	)
end
