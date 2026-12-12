--!strict
-- P11: win rate and rounds by party size (1-4), for every start point's encounter, at levels 1, 5 and 10.
-- Each size averages every rotation of the five schools (Ember+Glacier, Glacier+Tempest, ...), so no school mix is
-- favoured. Run: lune run tests/balance/sizes [battles]   (default 200 per party, seed 1234)
local GameShim = require("../lib/GameShim")
GameShim.build()
local BalanceSim = require("./BalanceSim")
local process = require("@lune/process")
local BATTLES = tonumber(process.args[1]) or 200
local schools = { "Ember", "Glacier", "Tempest", "Verdant", "Zephyr" }
local encounters = { "hollow_sentinel", "thornling_thicket", "hollow_sentinel_boss", "stormbound_colossus" }

print("| Encounter | Level | 1 | 2 | 3 | 4 |")
print("|---|---|---|---|---|---|")
for _, encounter in encounters do
	for _, level in { 1, 5, 10 } do
		local cells = {}
		for size = 1, 4 do
			local wins, rounds = 0, 0
			for start = 1, #schools do
				local decks = {}
				for i = 0, size - 1 do
					table.insert(decks, BalanceSim.schoolDeck(schools[(start + i - 1) % #schools + 1], level))
				end
				local s = BalanceSim.runParty(decks, BATTLES, 1234, encounter, level)
				wins += s.winRate
				rounds += s.averageRounds
			end
			table.insert(cells, string.format("%.0f%% %.1fr", wins / #schools * 100, rounds / #schools))
		end
		print(`| {encounter} | {level} | {table.concat(cells, " | ")} |`)
	end
end
local proto = {}
for size = 1, 4 do
	local s = BalanceSim.run(size, 1000, 42)
	table.insert(proto, string.format("%.1f%% %.1fr", s.winRate * 100, s.averageRounds))
end
print(`| prototype deck (test) | - | {table.concat(proto, " | ")} |`)
