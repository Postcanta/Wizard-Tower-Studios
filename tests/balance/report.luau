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

-- Level growth (G26): the starter decks at level 1, 3, 5 and 10 (+10 health a level, +1 starting energy from 5).
-- No equipment and no new spells, so real players at those levels do better.
for _, level in { 1, 3, 5, 10 } do
	local parts = {}
	for _, school in ProgressionConfig.Schools do
		for playerCount = 1, 2 do
			local deck = ProgressionConfig.StarterDecks[school] :: any
			local s = BalanceSim.run(playerCount, 2000, 1234, deck, nil, level)
			table.insert(parts, string.format("%s %dp %.0f%%", school, playerCount, s.winRate * 100))
		end
	end
	print(string.format("Sentinel at level %d: %s", level, table.concat(parts, ", ")))
end

-- New spells (G27): a level-4 deck per school using them, next to the starter deck at level 4.
local level4Decks = {
	Ember = {
		ember_flame_serpent = 2,
		ember_cinder_bolt = 2,
		ember_kindle = 2,
		ember_inferno_wyrm = 1,
		glacier_crystal_barrier = 2,
	},
	Glacier = {
		glacier_frost_lance = 3,
		glacier_hailstorm = 2,
		glacier_glacial_bastion = 1,
		glacier_crystal_barrier = 1,
		ember_cinder_bolt = 2,
	},
	Tempest = {
		tempest_static_strike = 3,
		tempest_ball_lightning = 2,
		tempest_thunder_drake = 1,
		ember_cinder_bolt = 2,
		glacier_crystal_barrier = 1,
	},
}
for _, school in ProgressionConfig.Schools do
	for _, which in { "starter", "G27" } do
		local deck = if which == "starter" then ProgressionConfig.StarterDecks[school] else level4Decks[school]
		local parts = {}
		for _, encounterId in { "hollow_sentinel", "thornling_thicket" } do
			for playerCount = 1, 2 do
				local s = BalanceSim.run(playerCount, 2000, 1234, deck :: any, encounterId, 4)
				table.insert(parts, string.format("%s %dp %.0f%%", encounterId, playerCount, s.winRate * 100))
			end
		end
		print(string.format("%s %s deck at level 4: %s", school, which, table.concat(parts, ", ")))
	end
end
