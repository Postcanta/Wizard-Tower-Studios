-- P9: a boss by level, solo and in pairs (400 battles each, seed 1234).
-- Run: lune run tests/balance/boss [encounterId]   (default hollow_sentinel_boss; also stormbound_colossus)
local process = require("@lune/process")
local BalanceSim = require("./BalanceSim")
local encounter = process.args[1] or "hollow_sentinel_boss"
BalanceSim.initiative = if process.args[2] == "initiative" then true else nil -- G42
-- P14: a party going into the Colossus decks one Steady Roots (it snaps).
local COUNTERS = encounter == "stormbound_colossus"
local schools = { "Ember", "Glacier", "Tempest", "Verdant", "Zephyr" }
for _, level in { 1, 5, 10 } do
	local line = `L{level}`
	for _, s in schools do
		local r = BalanceSim.runParty({ BalanceSim.schoolDeck(s, level, COUNTERS) }, 400, 1234, encounter, level)
		line ..= ` {s}:{math.round(r.winRate * 100)}%/{r.averageRounds}r`
	end
	for _, pair in { { "Ember", "Glacier" }, { "Tempest", "Verdant" }, { "Glacier", "Verdant" } } do
		local r = BalanceSim.runParty(
			{ BalanceSim.schoolDeck(pair[1], level, COUNTERS), BalanceSim.schoolDeck(pair[2], level, COUNTERS) },
			400,
			1234,
			encounter,
			level
		)
		line ..= ` {pair[1]}+{pair[2]}:{math.round(r.winRate * 100)}%`
	end
	print(line)
end
