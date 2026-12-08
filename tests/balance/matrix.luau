--!strict
-- G30/G32 balance matrix: `lune run tests/balance/matrix [battles]` prints docs/BALANCE.md's tables.
-- Every solo school and every unordered two-player pair, against the Hollow Sentinel and the Thornling packs, with
-- the starter decks at level 1 and each school's full deck at level 10 (BalanceSim.schoolDeck). Seeded, so the same
-- code gives the same numbers.
local GameShim = require("../lib/GameShim")
GameShim.build()
local BalanceSim = require("./BalanceSim")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")

local process = require("@lune/process")
local BATTLES = tonumber(process.args[1]) or 1000
local SEED = 1234
-- G42: `lune run tests/balance/matrix [battles] initiative` plays it in initiative order.
BalanceSim.initiative = if process.args[2] == "initiative" then true else nil

local schools = ProgressionConfig.Schools
local parties: { { string } } = {}
for _, a in schools do
	table.insert(parties, { a })
end
for i, a in schools do
	for j = i, #schools do
		table.insert(parties, { a, schools[j] })
	end
end

local enemies = { { id = nil :: string?, name = "Hollow Sentinel" }, { id = "thornling_thicket", name = "Thornlings" } }

print(`Seed {SEED}, {BATTLES} battles per row. Win %, average rounds, damage to enemies per energy spent, party`)
print("health left in won battles.")
for _, level in { 1, 10 } do
	for _, enemy in enemies do
		print("")
		print(`### Level {level} ({if level == 1 then "starter decks" else "full school decks"}) vs {enemy.name}`)
		print("")
		print("| Party | Win | Rounds | Damage/energy | Health left |")
		print("|---|---|---|---|---|")
		for _, party in parties do
			local decks = {}
			for _, school in party do
				table.insert(decks, BalanceSim.schoolDeck(school, level))
			end
			local s = BalanceSim.runParty(decks, BATTLES, SEED, enemy.id, level)
			print(
				string.format(
					"| %s | %.0f%% | %.1f | %.0f | %.0f%% |",
					table.concat(party, " + "),
					s.winRate * 100,
					s.averageRounds,
					s.damagePerEnergy,
					s.healthLeft * 100
				)
			)
		end
	end
end
