--!strict
-- Status chips and fighter details (P8b). Owner: U. Pure logic, no Instances. Turns a battle row (BattleState.RowView)
-- into short colored chips for its panel row ("Burn 2", "Shield 120", "Momentum 2") and into the details panel shown
-- when the row is hovered (desktop) or held (touch): health, the enemy's full plan, a sentence for each status and the
-- team-ups its statuses allow. Numbers come from the row and BattleRules / ReactionConfig, never written here.

local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local ReactionConfig = require("@game/ReplicatedStorage/Shared/Spells/ReactionConfig")

export type Chip = {
	key: string, -- stable id (tests, and the HUD reuses chip objects by position)
	text: string, -- on the chip: short
	short: string, -- P8b: shorter still, for narrow rows (phones): "Mom 2"
	color: string, -- Palette name for the chip's color bar
	detail: string, -- one sentence for the details panel
}

-- Same shape as SpellDetails.Details (the HUD draws both in one panel), plus a title color.
export type Details = {
	title: string,
	school: string,
	titleColor: string?,
	header: string,
	lines: { string },
	teamUps: { string },
}

-- The BattleState.RowView fields this module reads (kept loose: BattleState requires this module).
type Row = any

local StatusChips = {}

local function turns(n: number): string
	return if n == 1 then "1 more round" else `{n} more rounds`
end

-- Narrow rows (phones) use these shorter words; anything not listed keeps its text.
local SHORT: { [string]: (row: Row) -> string } = {
	Weakness = function(row)
		return `-{row.weakness}%`
	end,
	Vulnerable = function(row)
		return `Vuln +{row.vulnerable}%`
	end,
	Ward = function(row)
		local n = string.match(row.ward, "%((%d+)%)") or ""
		return (if string.find(row.ward, "Veiled", 1, true) then "Veil " else "Defl ") .. n
	end,
	Reflect = function(row)
		return `Refl {row.reflect}`
	end,
	Taunt = function()
		return "Taunt"
	end,
	Guard = function()
		return "Guard"
	end,
	Charm = function(row)
		return `+{row.charm}%`
	end,
	Momentum = function(row)
		return `Mom {row.momentum}`
	end,
	Vitality = function(row)
		return `Vit {row.vitality}`
	end,
	Tempo = function()
		return "Tempo"
	end,
	WeakTo = function(row)
		local parts = {}
		for school in string.gmatch(row.weakTo, "%a+") do
			table.insert(parts, string.sub(school, 1, 3))
		end
		return "Weak: " .. table.concat(parts, " ")
	end,
}

-- Chips in priority order: what the enemy will do, then trouble, protection, boosts, resources, weaknesses. (A
-- player's energy is on the row's name line, P8b.)
function StatusChips.forRow(row: Row): { Chip }
	local chips: { Chip } = {}
	local function add(key: string, text: string, color: string, detail: string)
		local short = SHORT[key]
		table.insert(
			chips,
			{ key = key, text = text, short = if short then short(row) else text, color = color, detail = detail }
		)
	end
	if row.intent then
		-- The telegraph is the most important thing on an enemy row: its own text, first (cut short if too long).
		local plan = string.gsub(row.intent, "^Next: ", "")
		add(
			"Intent",
			(if row.intentDanger then "⚠ " else "") .. plan,
			if row.intentDanger then "HealthLow" else "Mist",
			row.intent
		)
	end
	if row.burnTurns > 0 then
		add(
			"Burn",
			`Burn {row.burnTurns}`,
			"Burn",
			`Burning: takes {row.burnDamage or 0} damage at the end of each round, for up to {turns(row.burnTurns)}.`
		)
	end
	if row.frozen then
		add("Frozen", "Frozen", "Glacier", "Frozen: loses its next turn.")
	end
	if (row.weakness or 0) > 0 then
		add(
			"Weakness",
			`Weak -{row.weakness}%`,
			"HealthLow",
			`Weakened: its next damaging spell deals {row.weakness}% less.`
		)
	end
	if (row.mark or 0) > 0 then
		add("Mark", `Mark +{row.mark}%`, "Burn", `Marked: the next spell damage it takes is {row.mark}% bigger.`)
	end
	if (row.vulnerable or 0) > 0 then
		add(
			"Vulnerable",
			`Vulnerable +{row.vulnerable}%`,
			"HealthLow",
			`Vulnerable: takes {row.vulnerable}% more damage and can't act.`
		)
	end
	if row.shield > 0 then
		add(
			"Shield",
			`Shield {row.shield}`,
			"Shield",
			`Shield: absorbs the next {row.shield} damage before health (shields stack up to {BattleRules.ShieldCap}).`
		)
	end
	if row.ward then
		local veiled = string.find(row.ward, "Veiled", 1, true) ~= nil
		add(
			"Ward",
			row.ward,
			"Zephyr",
			if veiled
				then "Veiled: the next single-target enemy spell at it misses (not charged attacks)."
				else "Deflecting: the next single-target enemy spell at it hits another enemy instead."
		)
	end
	if (row.reflect or 0) > 0 then
		add(
			"Reflect",
			`Reflect {row.reflect}`,
			"Glacier",
			`Reflecting: {BattleRules.ReflectPercent}% of each spell hit goes back to the attacker, {row.reflect} left.`
		)
	end
	if row.taunting then
		add("Taunt", "Taunting", "Glacier", "Taunting: enemies' single-target spells must aim at it.")
	end
	if (row.guard or 0) > 0 then
		add("Guard", `Guard -{row.guard}%`, "Storm", `Guarding: takes {row.guard}% less damage this round.`)
	end
	if (row.charm or 0) > 0 then
		add("Charm", `Boost +{row.charm}%`, "Gold", `Boosted: its next damaging spell deals {row.charm}% more.`)
	end
	if (row.regenTurns or 0) > 0 then
		add(
			"Regen",
			`Regen {row.regenTurns}`,
			"Health",
			`Regenerating: heals at the end of each round, for {turns(row.regenTurns)}.`
		)
	end
	if (row.bondTurns or 0) > 0 then
		add(
			"Bond",
			`Bond {row.bondTurns}`,
			"Verdant",
			`Life Bond: part of each enemy spell hit on it goes to the ally who cast it, for {turns(row.bondTurns)}.`
		)
	end
	if row.tempo then
		add("Tempo", row.tempo, "Zephyr", `{row.tempo}: acts sooner or later only when initiative is on.`)
	end
	if (row.momentum or 0) > 0 then
		local m = BattleRules.Momentum
		add(
			"Momentum",
			`Momentum {row.momentum}`,
			"Zephyr",
			`Momentum {row.momentum}/{m.Max}: enemy spells deal {row.momentum * m.Guard}% less to it; empowered Zephyr spells spend it all.`
		)
	end
	if (row.vitality or 0) > 0 then
		add(
			"Vitality",
			`Vitality {row.vitality}`,
			"Verdant",
			`Vitality {row.vitality}/{BattleRules.Vitality.Max}: empowered Verdant spells spend it all for more damage and healing.`
		)
	end
	if row.storm then
		add("Storm", `Storm {row.storm}`, "Tempest", `Storm {row.storm}: when full it winds up Stormbreak on everyone.`)
	end
	if row.weakTo then
		add("WeakTo", `Weak to {row.weakTo}`, "Mist", `Takes extra damage from {row.weakTo} spells.`)
	end
	return chips
end

-- The chips that fit in `width` pixels, in order; the rest become one "+N" chip (also counted in `width`).
-- `measure` gives a chip's width for its text (the HUD measures real text; tests estimate).
function StatusChips.fit(
	chips: { Chip },
	width: number,
	measure: (text: string) -> number,
	gap: number
): ({ Chip }, number)
	local shown: { Chip } = {}
	local used = 0
	for index, chip in chips do
		local w = measure(chip.text)
		local left = #chips - index
		-- Keep room for a "+N" chip unless this is the last one.
		local reserve = if left > 0 then gap + measure(`+{left}`) else 0
		-- The first chip always shows (the HUD cuts its text short), so a long telegraph never vanishes.
		if index > 1 and used + w + reserve > width then
			return shown, #chips - #shown
		end
		table.insert(shown, chip)
		used += w + gap
	end
	return shown, 0
end

-- P7/P7b: what a status on this row lets the party set off (only the ones a row can show for sure).
local function teamUps(row: Row): { string }
	local hints = {}
	for _, reaction in ReactionConfig.All do
		local needs = if row.burnTurns > 0
				and row.isEnemy
				and reaction.setup == "Ember"
			then "Burning"
			elseif
				row.isEnemy
				and row.tempo
				and string.find(row.tempo, "Delayed", 1, true)
				and reaction.id == "Thunderstorm"
			then "Slowed"
			elseif not row.isEnemy and (row.momentum or 0) > 0 and reaction.id == "SecondWind" then "Momentum"
			else nil
		if needs then
			table.insert(hints, `{needs}: an ally's {reaction.trigger} spell can set off {reaction.displayName}`)
		end
	end
	return hints
end

function StatusChips.details(row: Row): Details
	local header = `Health {row.healthText}`
	if not row.isEnemy then
		local e = BattleRules.Energy
		header ..= ` · Energy {row.energy} (+{e.PerRound} a round, up to {e.Max})`
	end
	if row.defeated then
		header ..= " · Defeated"
	elseif not row.connected then
		header ..= " · Away"
	end
	local lines = {}
	for _, chip in StatusChips.forRow(row) do
		table.insert(lines, chip.detail)
	end
	if #lines == 0 then
		table.insert(lines, "No effects on it.")
	end
	return {
		title = row.name,
		school = "",
		titleColor = if row.isEnemy then "EnemyLight" else "Gold",
		header = header,
		lines = lines,
		teamUps = teamUps(row),
	}
end

return table.freeze(StatusChips)
