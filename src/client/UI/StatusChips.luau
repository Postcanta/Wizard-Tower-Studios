--!strict
-- Status chips and fighter details (P8b). Owner: U. Pure logic, no Instances. Turns a battle row (BattleState.RowView)
-- into short colored chips for its panel row ("Burn 2", "Shield 120", "Momentum 2") and into the details panel shown
-- when the row is hovered (desktop) or held (touch): health, the enemy's full plan, a sentence for each status and the
-- team-ups its statuses allow. Numbers come from the row and BattleRules / ReactionConfig, never written here.

local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local ReactionConfig = require("@game/ReplicatedStorage/Shared/Spells/ReactionConfig")
local TelegraphArt = require("@game/ReplicatedStorage/Shared/Art/TelegraphArt")
local StatusIcons = require("@game/ReplicatedStorage/Shared/Art/StatusIcons")

export type Chip = {
	key: string, -- stable id (tests, and the HUD reuses chip objects by position)
	text: string, -- on the chip: short
	short: string, -- P8b: shorter still, for narrow rows (phones): "Mom 2"
	color: string, -- Palette name for the chip's color bar
	detail: string, -- one sentence for the details panel
	icon: string?, -- A batch 6: the status's icon (a StatusKind, the key of its icon); nil = words only
	-- A batch 6: badges on the icon, only for what the words don't already say ("Burn 2" says its rounds):
	count: number?, -- stacks (2 or more burns)
	rounds: number?, -- rounds it still holds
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
		return `Pow +{row.charm}%`
	end,
	Haste = function(row)
		return `Hst +{row.haste}`
	end,
	Slow = function(row)
		return `Slow -{row.delay}`
	end,
	Stunned = function()
		return "Stun"
	end,
	Momentum = function(row)
		return `Mom {row.momentum}`
	end,
	Plan = function(row) -- P10p: just the spell
		return string.match(row.plan, "^(.-) at ") or string.match(row.plan, "^(.-) on ") or row.plan
	end,
	Vitality = function(row)
		return `Vit {row.vitality}`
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
	type Extra = { icon: string?, count: number?, rounds: number? }
	local function add(key: string, text: string, color: string, detail: string, extra: Extra?)
		local short = SHORT[key]
		local more: Extra = extra or {}
		table.insert(chips, {
			key = key,
			text = text,
			short = if short then short(row) else text,
			color = color,
			detail = detail,
			icon = more.icon,
			count = more.count,
			rounds = if more.rounds and more.rounds > 0 then more.rounds else nil,
		})
	end
	if row.intent then
		-- The telegraph is the most important thing on an enemy row: its own text, first (cut short if too long).
		local plan = string.gsub(row.intent, "^Next: ", "")
		add(
			"Intent",
			(if row.intentDanger then "⚠ " else "") .. plan,
			if row.intentDanger then "HealthLow" else "Mist",
			row.intent,
			{ icon = if row.intentKind then (TelegraphArt.Icons :: any)[row.intentKind] else nil } -- A batch 7
		)
	end
	-- P10p: what the chosen card would set off on this row (or an enemy reaction coming at it), then a teammate's plan.
	if row.reaction then
		local status = row.reactionStatus
		add(
			"Reaction",
			row.reaction,
			if status == "Ready" then "Gold" elseif status == "Enemy" then "HealthLow" else "Mist",
			row.reactionLines[1] or row.reaction
		)
	end
	if row.plan then
		add("Plan", `Plans {row.plan}`, "Parchment", `Chose {row.plan} this round.`)
	end
	if row.burnTurns > 0 then
		local stacks = row.burnStacks or 1
		add(
			"Burn",
			`Burn {row.burnTurns}`,
			"Burn",
			(if stacks > 1 then `Burning ({stacks} burns)` else "Burning")
				.. `: takes {row.burnDamage or 0} damage at the end of each round, for up to {turns(row.burnTurns)}.`,
			{ icon = "Burn", count = if stacks > 1 then stacks else nil }
		)
	end
	if row.frozen then
		local n = row.frozenTurns or 1
		add(
			"Frozen",
			"Frozen",
			"Glacier",
			if n > 1 then `Frozen: loses its next {n} turns.` else "Frozen: loses its next turn.",
			{ icon = "Freeze", rounds = n }
		)
	end
	if row.stunned then
		add("Stunned", "Stunned", "Tempest", "Stunned: its spell this round fizzles.", { icon = "Interrupt" })
	end
	if (row.weakness or 0) > 0 then
		add(
			"Weakness",
			`Weak -{row.weakness}%`,
			"HealthLow",
			`Weakened: its next damaging spell deals {row.weakness}% less damage.`,
			{ icon = "Weakness" }
		)
	end
	if (row.mark or 0) > 0 then
		add(
			"Mark",
			`Mark +{row.mark}%`,
			"Burn",
			`Marked: the next spell damage it takes is {row.mark}% bigger.`,
			{ icon = "Mark" }
		)
	end
	if (row.vulnerable or 0) > 0 then
		add(
			"Vulnerable",
			`Vulnerable +{row.vulnerable}%`,
			"HealthLow",
			`Vulnerable: takes {row.vulnerable}% more damage and can't act.`,
			{ icon = "Vulnerable", rounds = row.vulnerableTurns }
		)
	end
	if row.shield > 0 then
		add(
			"Shield",
			`Shield {row.shield}`,
			"Shield",
			`Shield: absorbs the next {row.shield} damage before health (shields stack up to {BattleRules.ShieldCap}).`,
			{ icon = "Shield" }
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
				else "Deflecting: the next single-target enemy spell at it hits another enemy instead.",
			{ icon = if veiled then "Evade" else "Deflect" }
		)
	end
	if (row.reflect or 0) > 0 then
		add(
			"Reflect",
			`Reflect {row.reflect}`,
			"Glacier",
			`Reflecting: {BattleRules.ReflectPercent}% of each spell hit goes back to the attacker, {row.reflect} left.`,
			{ icon = "Reflect" }
		)
	end
	if row.taunting then
		add(
			"Taunt",
			"Taunting",
			"Glacier",
			"Taunting: enemies' single-target spells must aim at it.",
			{ icon = "Taunt", rounds = row.tauntTurns }
		)
	end
	if (row.guard or 0) > 0 then
		add(
			"Guard",
			`Guard -{row.guard}%`,
			"Storm",
			`Guarding: takes {row.guard}% less damage this round.`,
			{ icon = "Guarded" }
		)
	end
	if (row.charm or 0) > 0 then
		-- A batch 6: a damage boost, worded apart from Haste (turn order).
		add(
			"Charm",
			`Power +{row.charm}%`,
			"Gold",
			`Empowered: its next damaging spell deals {row.charm}% more damage (damage only; it doesn't act sooner).`,
			{ icon = "Charm" }
		)
	end
	if (row.regenTurns or 0) > 0 then
		add(
			"Regen",
			`Regen {row.regenTurns}`,
			"Health",
			`Regenerating: heals at the end of each round, for {turns(row.regenTurns)}.`,
			{ icon = "Regen" }
		)
	end
	if (row.bondTurns or 0) > 0 then
		add(
			"Bond",
			`Bond {row.bondTurns}`,
			"Verdant",
			`Life Bond: part of each enemy spell hit on it goes to the ally who cast it, for {turns(row.bondTurns)}.`,
			{ icon = "Bond" }
		)
	end
	if (row.focusedTurns or 0) > 0 then
		-- P14: Steady Roots. P16: its own icon on the second sheet once that is uploaded; the Bond leaf until then.
		add(
			"Focused",
			`Focused {row.focusedTurns}`,
			"Gold", -- P17: gold, like its icon
			`Focused: the next interrupt on it is shrugged off, for {turns(row.focusedTurns)}.`,
			{ icon = if StatusIcons.get("Focused") then "Focused" else "Bond" }
		)
	end
	-- G42 (A batch 6): turn order, worded apart from damage boosts.
	if (row.haste or 0) > 0 then
		add(
			"Haste",
			`Haste +{row.haste}`,
			"Zephyr",
			`Hasted: acts {row.haste} initiative sooner, for {turns(row.hasteTurns or 1)} (turn order only, not damage; when initiative is on).`,
			{ icon = "Hasted", rounds = row.hasteTurns }
		)
	end
	if (row.delay or 0) > 0 then
		add(
			"Slow",
			`Slowed -{row.delay}`,
			"Mist",
			`Slowed: acts {row.delay} initiative later, for {turns(row.delayTurns or 1)} (turn order only, not damage; when initiative is on).`,
			{ icon = "Delayed", rounds = row.delayTurns }
		)
	end
	if (row.momentum or 0) > 0 then
		local m = BattleRules.Momentum
		add(
			"Momentum",
			`Momentum {row.momentum}`,
			"Zephyr",
			`Momentum {row.momentum}/{m.Max}: enemy spells deal {row.momentum * m.Guard}% less to it; empowered Zephyr spells spend it all.`,
			{ icon = "Momentum" }
		)
	end
	if (row.vitality or 0) > 0 then
		add(
			"Vitality",
			`Vitality {row.vitality}`,
			"Verdant",
			`Vitality {row.vitality}/{BattleRules.Vitality.Max}: empowered Verdant spells spend it all for more damage and healing.`,
			{ icon = "Vitality" }
		)
	end
	if row.storm then
		add(
			"Storm",
			`Storm {row.storm}`,
			"Tempest",
			`Storm {row.storm}: when full it winds up Stormbreak on everyone.`,
			{ icon = "Storm" }
		)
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
			elseif row.isEnemy and (row.delay or 0) > 0 and reaction.id == "Thunderstorm" then "Slowed"
			elseif not row.isEnemy and (row.momentum or 0) > 0 and reaction.id == "SecondWind" then "Momentum"
			else nil
		if needs then
			local who = if reaction.category == "Elemental" then "a" else "a teammate's"
			table.insert(hints, `{needs}: {who} {reaction.trigger} spell can set off {reaction.displayName}`)
		end
	end
	-- P10p: enemy reactions: a player burning from one enemy can be Overcharged by another enemy's lightning.
	if not row.isEnemy and row.burnFromEnemy then
		for _, reaction in ReactionConfig.All do
			if reaction.enemies and reaction.category == "TeamUp" and reaction.status == "Burn" then
				table.insert(
					hints,
					`Burning from an enemy: another enemy's {reaction.trigger} spell can set off {reaction.displayName} on them`
				)
			end
		end
	end
	-- P10p: what the chosen card would set off here, or an enemy reaction coming; a teammate's plan and what it sets up.
	for _, line in row.reactionLines or {} do
		table.insert(hints, line)
	end
	for _, line in row.planLines or {} do
		table.insert(hints, line)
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
