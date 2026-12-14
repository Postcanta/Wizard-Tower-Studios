--!strict
-- P16 balance sims. Run: lune run tests/balance/p16 <suite> [patches] [battles]
--   suite: verdant | decks | wand | combined      patches: comma-separated SpellExperiments names, or "-"
-- Seeded (1234). Prints compact lines; docs/proposals/P16-combat-balance.md has the tables made from them.
local GameShim = require("../lib/GameShim")
GameShim.build()
local process = require("@lune/process")
local SpellExperiments = require("@game/ReplicatedStorage/Shared/Spells/SpellExperiments")
local suite = process.args[1] or "verdant"
if process.args[2] and process.args[2] ~= "-" then
	SpellExperiments.active = string.split(process.args[2], ",") -- before anything requires SpellConfig
end
local BATTLES = tonumber(process.args[3]) or 200
local BalanceSim = require("./BalanceSim")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

local SEED = 1234
local SCHOOLS = { "Ember", "Glacier", "Tempest", "Verdant", "Zephyr" }
local ENCOUNTERS = { "hollow_sentinel", "thornling_thicket", "hollow_sentinel_boss", "stormbound_colossus" }
local FOUR = { "Ember", "Glacier", "Verdant", "Zephyr" }

local function enc(id: string): string?
	return if id == "hollow_sentinel" then nil else id
end

local function line(label: string, s: any, battles: number): string
	return string.format(
		"%s win %3.0f%% rounds %4.1f max %2d out %3.0f%% lostOut %3.0f%% backstop %3.0f%% teamups %.2f fizzles %.2f atkE %3.0f%%",
		label,
		s.winRate * 100,
		s.averageRounds,
		s.longest,
		s.exhausted / battles * 100,
		s.outOfSpells / battles * 100,
		s.timeouts / battles * 100,
		s.teamUps,
		s.fizzles,
		s.attackEnergy / math.max(1, s.attackEnergy + s.supportEnergy) * 100
	)
end

local function usage(s: any, school: string): string
	local parts, total = {}, 0
	for _, n in s.casts do
		total += n
	end
	for id, n in s.casts do
		local spell = SpellConfig.ById[id]
		if spell and (spell.school == school or id == "wand_attack") then
			table.insert(parts, { id = id, n = n })
		end
	end
	table.sort(parts, function(a, b)
		return a.n > b.n
	end)
	local out = {}
	for _, p in parts do
		table.insert(out, `{string.gsub(p.id, "^%a+_", "")} {math.round(p.n / total * 100)}%`)
	end
	return table.concat(out, ", ")
end

local function party(schools: { string }, level: number, f: (string, number) -> any): { any }
	local decks = {}
	for _, school in schools do
		table.insert(decks, f(school, level))
	end
	return decks
end

print(`P16 {suite}; patches: {table.concat(SpellExperiments.active, ",")}; {BATTLES} battles; seed {SEED}`)
do -- what the patches did to Verdant's attacks (a check that they took)
	local touch, guardian = SpellConfig.ById.verdant_natures_touch, SpellConfig.ById.verdant_ancient_guardian
	print(
		`Nature's Touch {touch.effects[1].min}-{touch.effects[1].max} empower {touch.empower}; Ancient Guardian {guardian.effects[1].min}-{guardian.effects[1].max} cost {guardian.cost}; wand {SpellConfig.ById.wand_attack ~= nil}`
	)
end

if suite == "verdant" then
	-- Today's rules (round limit), today's sim decks; every school solo for reference, Verdant in parties.
	for _, e in { "stormbound_colossus", "hollow_sentinel_boss", "hollow_sentinel", "thornling_thicket" } do
		for _, level in { 5, 10 } do
			local deckOf = function(school: string, lv: number)
				return BalanceSim.schoolDeck(school, lv, e == "stormbound_colossus")
			end
			for _, schools in
				{
					{ "Ember" },
					{ "Glacier" },
					{ "Tempest" },
					{ "Verdant" },
					{ "Zephyr" },
					{ "Glacier", "Verdant" },
					{ "Tempest", "Verdant" },
					FOUR,
				}
			do
				local s = BalanceSim.runParty(party(schools, level, deckOf), BATTLES, SEED, enc(e), level)
				local label = string.format("%-22s L%-2d %-28s", e, level, table.concat(schools, "+"))
				print(
					line(label, s, BATTLES)
						.. (if #schools == 1 and schools[1] == "Verdant" then "  | " .. usage(s, "Verdant") else "")
				)
			end
		end
	end
elseif suite == "decks" then
	-- Finite decks: deck size x copy limit, the priority deck builder (BalanceSim.buildDeck), solo and four.
	BalanceSim.finiteDeck = true
	for _, e in ENCOUNTERS do
		for _, level in { 1, 3, 5, 10 } do
			for _, schools in { { "Ember" }, { "Glacier" }, { "Tempest" }, { "Verdant" }, { "Zephyr" }, FOUR } do
				for _, copies in { 3, 4, 5 } do
					local cells = {}
					for _, size in { 12, 16, 20, 24, 30 } do
						local decks = party(schools, level, function(school, lv)
							return BalanceSim.buildDeck(school, lv, size, copies)
						end)
						local cards = 0
						for _, n in decks[1] do
							cards += n
						end
						local s = BalanceSim.runParty(decks, BATTLES, SEED, enc(e), level)
						table.insert(
							cells,
							string.format(
								"%d:%3.0f%%/%2.0f%%/%4.1f/%d",
								cards,
								s.winRate * 100,
								s.exhausted / BATTLES * 100,
								s.averageRounds,
								s.longest
							)
						)
					end
					print(
						string.format(
							"%-21s L%-2d %-26s c%d %s",
							e,
							level,
							table.concat(schools, "+"),
							copies,
							table.concat(cells, "  ")
						)
					)
				end
			end
		end
	end
elseif suite == "wand" or suite == "combined" then
	-- Finite decks with the proposed 20-card decks (BalanceSim.schoolDeck at capacity 20).
	BalanceSim.finiteDeck = true
	local function run(label: string, e: string, level: number, schools: { string })
		local decks = party(schools, level, function(school, lv)
			return BalanceSim.schoolDeck(school, lv, e == "stormbound_colossus", 20)
		end)
		local s = BalanceSim.runParty(decks, BATTLES, SEED, enc(e), level)
		print(line(string.format("%-14s %-21s L%-2d %-26s", label, e, level, table.concat(schools, "+")), s, BATTLES))
	end
	local parties =
		{ { "Ember" }, { "Glacier" }, { "Tempest" }, { "Verdant" }, { "Zephyr" }, { "Glacier", "Verdant" }, FOUR }
	if suite == "wand" then
		for _, e in ENCOUNTERS do
			for _, level in { 1, 5, 10 } do
				for _, schools in parties do
					run("finite", e, level, schools)
				end
			end
		end
	else
		local modes = {
			{ "base", false, false, nil },
			{ "initiative", true, false, nil },
			{ "naive-snaps", false, true, nil },
			{ "join-r3", false, false, 3 },
			{ "all", true, true, 3 },
		}
		for _, e in { "stormbound_colossus", "thornling_thicket", "hollow_sentinel_boss" } do
			for _, level in { 5, 10 } do
				for _, schools in
					{ { "Verdant" }, { "Glacier" }, { "Glacier", "Verdant" }, { "Tempest", "Verdant" }, FOUR }
				do
					for _, mode in modes do
						if #schools > 1 or mode[4] == nil then
							BalanceSim.initiative = if mode[2] then true else nil
							BalanceSim.p16.ignoreSnaps = mode[3] :: boolean
							BalanceSim.joinAt = mode[4] :: number?
							run(mode[1] :: string, e, level, schools)
						end
					end
				end
			end
		end
	end
end
