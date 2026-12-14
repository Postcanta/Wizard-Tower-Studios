--!strict
-- P17 sims. Run: lune run tests/balance/p17 <suite> [patches] [battles]
--   progression: today's game vs finite decks from level 3 (built to capacity: full; the level-3 fill-up kept: lazy),
--   with and without the wand; levels 1-2 always reshuffle
--   wand: finite + full decks + wand, for a wand damage patch (WandWeak, WandStrong); with "only": the wand-only bot
-- Seeded (1234). One line per cell: win% / average rounds / longest / lost out of cards % / backstop % / wand share
-- of casts %.
local GameShim = require("../lib/GameShim")
GameShim.build()
local process = require("@lune/process")
local SpellExperiments = require("@game/ReplicatedStorage/Shared/Spells/SpellExperiments")
local suite = process.args[1] or "progression"
if process.args[2] and process.args[2] ~= "-" then
	SpellExperiments.active = string.split(process.args[2], ",")
end
local BATTLES = tonumber(process.args[3]) or 100
local only = process.args[4] == "only"
local BalanceSim = require("./BalanceSim")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local Equipment = require("@game/ReplicatedStorage/Shared/Progression/Equipment")

local SEED = 1234
local ENCOUNTERS = { "hollow_sentinel", "thornling_thicket", "hollow_sentinel_boss", "stormbound_colossus" }
local PARTIES = {
	{ "Ember" },
	{ "Glacier" },
	{ "Tempest" },
	{ "Verdant" },
	{ "Zephyr" },
	{ "Glacier", "Verdant" },
	{ "Ember", "Glacier", "Verdant", "Zephyr" },
}
local LEVELS = { 1, 3, 5, 7, 10 }

local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local FROM = ProgressionConfig.FiniteDeck.FromLevel

-- P17b: a finite deck at `level`: built to the deck's capacity (full), or a player who kept the deck the one-time
-- fill-up gave them at FromLevel (lazy: the starter, filled to that level's capacity from spells unlocked by then).
local function finiteDeck(school: string, level: number, lazy: boolean): any
	if lazy then
		local data = Profile.new(0)
		data.school = school :: any
		data.level = FROM
		data.deck = table.clone(ProgressionConfig.StarterDecks[school :: any])
		Profile.topUpDeck(data, true)
		return data.deck
	end
	local cap, copies = Equipment.deckLimits(level, school)
	return BalanceSim.buildDeck(school, level, cap, copies)
end

local function cell(s: any): string
	local total, wand = 0, s.casts[Equipment.wand().spellId] or 0
	for _, n in s.casts do
		total += n
	end
	return string.format(
		"%3.0f/%4.1f/%2d/%3.0f/%2.0f/%2.0f",
		s.winRate * 100,
		s.averageRounds,
		s.longest,
		s.outOfSpells / BATTLES * 100,
		s.timeouts / BATTLES * 100,
		wand / math.max(1, total) * 100
	)
end

local function run(e: string, level: number, schools: { string }, mode: string): string
	-- P17b: finite decks only from FROM; below it every mode plays today's reshuffling deck (with the wand if on).
	local finite = mode ~= "base" and level >= FROM
	BalanceSim.finiteDeck = if finite then true else nil
	BalanceSim.wand = if string.find(mode, "wand") then true else nil
	local decks = {}
	for _, school in schools do
		table.insert(
			decks,
			if not finite
				then BalanceSim.schoolDeck(school, level, e == "stormbound_colossus")
				else finiteDeck(school, level, string.find(mode, "lazy") ~= nil)
		)
	end
	local s = BalanceSim.runParty(decks, BATTLES, SEED, if e == "hollow_sentinel" then nil else e, level)
	return cell(s)
end

print(`P17 {suite}; patches: {table.concat(SpellExperiments.active, ",")}; {BATTLES} battles; seed {SEED}`)
local modes = if suite == "progression" then { "base", "full", "full+wand", "lazy+wand" } else { "full+wand" }
BalanceSim.p16.wandOnly = only
print("encounter L party | " .. table.concat(modes, " | "))
for _, e in ENCOUNTERS do
	for _, level in LEVELS do
		for _, schools in PARTIES do
			local cells = {}
			for _, mode in modes do
				table.insert(cells, run(e, level, schools, mode))
			end
			print(
				string.format(
					"%-20s L%-2d %-28s | %s",
					e,
					level,
					table.concat(schools, "+"),
					table.concat(cells, " | ")
				)
			)
		end
	end
end
