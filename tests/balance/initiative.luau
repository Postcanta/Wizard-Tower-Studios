--!strict
-- G42: initiative prototype check. Each row: win % and rounds with player-first order -> with initiative order, same
-- seed, for parties of one to four (P11).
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
	{ "Zephyr" }, -- P6
	{ "Ember", "Tempest" },
	{ "Glacier", "Glacier" },
	{ "Tempest", "Tempest" },
	{ "Tempest", "Verdant" },
	{ "Tempest", "Zephyr" },
	{ "Glacier", "Zephyr" },
	-- P11: parties of three and four.
	{ "Ember", "Glacier", "Verdant" },
	{ "Tempest", "Tempest", "Zephyr" },
	{ "Glacier", "Verdant", "Zephyr" },
	{ "Ember", "Glacier", "Tempest", "Verdant" },
	{ "Ember", "Tempest", "Verdant", "Zephyr" },
	{ "Tempest", "Tempest", "Tempest", "Tempest" },
}
local fights = {
	{ level = 1, id = nil :: string?, name = "Sentinel" },
	{ level = 1, id = "thornling_thicket", name = "Thornlings" },
	{ level = 10, id = nil :: string?, name = "Sentinel" },
	{ level = 10, id = "thornling_thicket", name = "Thornlings" },
	{ level = 10, id = "hollow_sentinel_boss", name = "Sentinel boss" },
	{ level = 10, id = "stormbound_colossus", name = "Colossus" },
}
-- Per row: win % and average rounds, player-first -> initiative. Per party size: the average change.
local total, count = 0, 0
local bySize: { [number]: { sum: number, n: number, rounds: number, worst: number, worstRow: string } } = {}
for _, fight in fights do
	print(`L{fight.level} {fight.name}:`)
	for _, party in parties do
		local decks = {}
		for _, school in party do
			table.insert(decks, BalanceSim.schoolDeck(school, fight.level))
		end
		BalanceSim.initiative = false
		local off = BalanceSim.runParty(decks, BATTLES, SEED, fight.id, fight.level)
		BalanceSim.initiative = true
		local on = BalanceSim.runParty(decks, BATTLES, SEED, fight.id, fight.level)
		local change = (on.winRate - off.winRate) * 100
		total += change
		count += 1
		local name = table.concat(party, "+")
		local size = bySize[#party] or { sum = 0, n = 0, rounds = 0, worst = math.huge, worstRow = "" }
		bySize[#party] = size
		size.sum += change
		size.n += 1
		size.rounds += on.averageRounds - off.averageRounds
		if change < size.worst then
			size.worst, size.worstRow = change, `{name} L{fight.level} {fight.name}`
		end
		print(
			string.format(
				"  %-32s %3d%% -> %3d%%  (%+4.0f)  rounds %4.1f -> %4.1f  timeouts %d -> %d",
				name,
				math.round(off.winRate * 100),
				math.round(on.winRate * 100),
				change,
				off.averageRounds,
				on.averageRounds,
				off.timeouts,
				on.timeouts
			)
		)
	end
end
for size = 1, 4 do
	local s = bySize[size]
	if s then
		print(
			string.format(
				"party of %d: average %+.1f points, rounds %+.2f, worst %+.0f (%s)",
				size,
				s.sum / s.n,
				s.rounds / s.n,
				s.worst,
				s.worstRow
			)
		)
	end
end
print(string.format("average change: %+.1f points", total / count))
