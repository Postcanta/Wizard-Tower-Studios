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

-- Starter decks (ProgressionConfig.StarterDecks): what a new player brings to their first Sentinel.
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
for _, school in ProgressionConfig.Schools do
	for playerCount = 1, 2 do
		local deck = ProgressionConfig.StarterDecks[school] :: any
		local s = BalanceSim.run(playerCount, 2000, 1234, deck)
		print(string.format("%s starter, %d player(s): win %.0f%%", school, playerCount, s.winRate * 100))
	end
end

-- Thornling packs (G24): the starter decks against the Thornling Thicket (two, plus one per extra player).
for _, school in ProgressionConfig.Schools do
	for playerCount = 1, 2 do
		local deck = ProgressionConfig.StarterDecks[school] :: any
		local s = BalanceSim.run(playerCount, 2000, 1234, deck, "thornling_thicket")
		print(
			string.format(
				"%s starter vs Thornlings, %d player(s): win %.0f%%, rounds avg %.1f",
				school,
				playerCount,
				s.winRate * 100,
				s.averageRounds
			)
		)
	end
end
