--!strict
-- P15: the round-limit system against finite decks (BattleRules.FiniteDeck), seeded.
-- Run: lune run tests/balance/finite [battles] [encounter]   (default 200 battles per cell, every encounter)
-- Four modes per party: "Limit" (today: 20-round limit, decks reshuffle, decks up to 16 cards), "Limit 20" (today's
-- rules with decks filled to the proposed 20: what the bigger deck alone does), "Finite 16" (finite decks, today's
-- decks) and "Finite 20" (finite decks, decks filled to 20, BalanceSim.schoolDeck).
-- Columns: win %, average rounds, longest, battles where a player ran out of cards, losses for that, losses to the
-- backstop (round limit or safety rounds), team-ups and player fizzles per battle, deck size.
local GameShim = require("../lib/GameShim")
GameShim.build()
local BalanceSim = require("./BalanceSim")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")

local process = require("@lune/process")
local BATTLES = tonumber(process.args[1]) or 200
local ONLY = process.args[2]
local SEED = 1234

local encounters = {
	{ id = nil :: string?, name = "Hollow Sentinel" },
	{ id = "thornling_thicket", name = "Thornlings" },
	{ id = "hollow_sentinel_boss", name = "Hollow Sentinel boss" },
	{ id = "stormbound_colossus", name = "Stormbound Colossus" },
}
local parties = {
	{ "Ember" },
	{ "Glacier" },
	{ "Tempest" },
	{ "Verdant" },
	{ "Zephyr" },
	{ "Ember", "Glacier" },
	{ "Tempest", "Verdant" },
	{ "Glacier", "Verdant" },
	{ "Ember", "Glacier", "Verdant", "Zephyr" },
}
local modes = {
	{ name = "Limit", finite = false, capacity = nil :: number? },
	{ name = "Limit 20", finite = false, capacity = BattleRules.FiniteDeck.DeckCapacity },
	{ name = "Finite 16", finite = true, capacity = nil },
	{ name = "Finite 20", finite = true, capacity = BattleRules.FiniteDeck.DeckCapacity },
}

print(`Seed {SEED}, {BATTLES} battles per cell. Safety rounds {BattleRules.FiniteDeck.SafetyRounds}.`)
for _, encounter in encounters do
	if not ONLY or ONLY == (encounter.id or "hollow_sentinel") then
		for _, level in { 1, 5, 10 } do
			print("")
			print(`### {encounter.name}, level {level}`)
			print("")
			print(
				"| Party | Mode | Deck | Win | Rounds | Longest | Ran out | Lost: out | Lost: backstop | Team-ups | Fizzles |"
			)
			print("|---|---|---|---|---|---|---|---|---|---|---|")
			for _, party in parties do
				for _, mode in modes do
					local decks = {}
					local size = 0
					for _, school in party do
						local deck =
							BalanceSim.schoolDeck(school, level, encounter.id == "stormbound_colossus", mode.capacity)
						for _, copies in deck do
							size += copies
						end
						table.insert(decks, deck)
					end
					BalanceSim.finiteDeck = mode.finite
					local s = BalanceSim.runParty(decks, BATTLES, SEED, encounter.id, level)
					print(
						string.format(
							"| %s | %s | %.0f | %.0f%% | %.1f | %d | %.0f%% | %.0f%% | %.0f%% | %.2f | %.2f |",
							table.concat(party, " + "),
							mode.name,
							size / #party,
							s.winRate * 100,
							s.averageRounds,
							s.longest,
							s.exhausted / BATTLES * 100,
							s.outOfSpells / BATTLES * 100,
							s.timeouts / BATTLES * 100,
							s.teamUps,
							s.fizzles
						)
					)
				end
			end
		end
	end
end
