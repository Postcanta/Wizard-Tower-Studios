-- P9: the Hollow Sentinel boss by level, solo and in pairs (400 battles each, seed 1234). Run: lune run tests/balance/boss
local BalanceSim = require("./BalanceSim")
local schools = { "Ember", "Glacier", "Tempest", "Verdant" }
for _, level in { 1, 5, 10 } do
	local line = `L{level}`
	for _, s in schools do
		local r = BalanceSim.runParty({ BalanceSim.schoolDeck(s, level) }, 400, 1234, "hollow_sentinel_boss", level)
		line ..= ` {s}:{math.round(r.winRate * 100)}%/{r.averageRounds}r`
	end
	for _, pair in { { "Ember", "Glacier" }, { "Tempest", "Verdant" }, { "Glacier", "Verdant" } } do
		local r = BalanceSim.runParty(
			{ BalanceSim.schoolDeck(pair[1], level), BalanceSim.schoolDeck(pair[2], level) },
			400,
			1234,
			"hollow_sentinel_boss",
			level
		)
		line ..= ` {pair[1]}+{pair[2]}:{math.round(r.winRate * 100)}%`
	end
	print(line)
end
