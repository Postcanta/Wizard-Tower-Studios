--!strict
-- G42: initiative prototype check. Each row: win % with player-first order -> with initiative order, same seed.
-- Run: lune run tests/balance/initiative [battles]
local GameShim = require("../lib/GameShim")
GameShim.build()
local process = require("@lune/process")
local BalanceSim = require("./BalanceSim")

local BATTLES = tonumber(process.args[1]) or 400
local SEED = 1234
local parties = {
	{ "Ember" },
	{ "Glacier" },
	{ "Tempest" },
	{ "Verdant" },
	{ "Ember", "Tempest" },
	{ "Glacier", "Glacier" },
	{ "Tempest", "Tempest" },
	{ "Tempest", "Verdant" },
	{ "Zephyr" }, -- P6
	{ "Tempest", "Zephyr" },
	{ "Glacier", "Zephyr" },
}
local fights = {
	{ level = 1, id = nil :: string?, name = "Sentinel" },
	{ level = 10, id = nil :: string?, name = "Sentinel" },
	{ level = 10, id = "thornling_thicket", name = "Thornlings" },
	{ level = 10, id = "hollow_sentinel_boss", name = "Sentinel boss" },
	{ level = 10, id = "stormbound_colossus", name = "Colossus" },
}
local total, count = 0, 0
for _, fight in fights do
	local line = `L{fight.level} {fight.name}:`
	for _, party in parties do
		local decks = {}
		for _, school in party do
			table.insert(decks, BalanceSim.schoolDeck(school, fight.level))
		end
		BalanceSim.initiative = false
		local off = BalanceSim.runParty(decks, BATTLES, SEED, fight.id, fight.level).winRate
		BalanceSim.initiative = true
		local on = BalanceSim.runParty(decks, BATTLES, SEED, fight.id, fight.level).winRate
		total += (on - off) * 100
		count += 1
		line ..= ` {table.concat(party, "+")} {math.round(off * 100)}->{math.round(on * 100)}`
	end
	print(line)
end
print(string.format("average change: %+.1f points", total / count))
