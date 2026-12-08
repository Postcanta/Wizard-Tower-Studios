--!strict
-- Card inspection text (P8a). Owner: U. Turns a spell's data into short, exact lines for the HUD's details panel:
-- cost, targets, every effect with its numbers and durations, speed, its school resource and the team-up reactions
-- it can set off or set up. Built from SpellConfig, BattleRules and ReactionConfig only, so it never drifts from the
-- rules (a test checks every spell and every effect kind has words).

local BattleRules = require("./BattleRules")
local ReactionConfig = require("./ReactionConfig")
local SpellConfig = require("./SpellConfig")
local SpellSpeed = require("./SpellSpeed")

type Spell = SpellConfig.Spell
type Effect = SpellConfig.Effect

export type Details = {
	title: string,
	school: string,
	titleColor: string?, -- P8b: Palette name for the title (else the school's glow)
	header: string, -- e.g. "Zephyr · 2 energy · One enemy"
	lines: { string }, -- one per effect, then resource and charge lines
	teamUps: { string }, -- e.g. "Sets off Wildfire: ...", "Sets up Thunderstorm: ..."
}

-- P8a2: what a card face says, in as few words as will do: "School · targets", a short line per effect, then which
-- team-ups it sets off or up (the grown card only).
export type Face = {
	header: string, -- e.g. "Zephyr · 1 enemy · Fast"
	lines: { string }, -- e.g. "140-160 damage", "+1 Momentum"
	teamUps: { string }, -- e.g. "Sets off: Wildfire", "Sets up: Second Wind"
}

export type Options = {
	initiative: boolean?, -- show Fast / Slow (only matters in initiative battles)
}

local SpellDetails = {}

SpellDetails.TargetText = table.freeze({
	SingleEnemy = "One enemy",
	AllEnemies = "Every enemy",
	SingleAlly = "One ally or you",
	AllAllies = "Your whole team",
	FallenAlly = "A fallen ally",
} :: { [string]: string })

-- P8a2: targets in card words.
SpellDetails.ShortTarget = table.freeze({
	SingleEnemy = "1 enemy",
	AllEnemies = "All enemies",
	SingleAlly = "Ally or you",
	AllAllies = "Whole team",
	FallenAlly = "Fallen ally",
} :: { [string]: string })

local function rounds(n: number): string
	return if n == 1 then "1 round" else `{n} rounds`
end

-- "this round" or "this round and 2 more"
local function window(more: number): string
	return if more <= 0 then "this round" else `this round and {more} more`
end

local function resourceOf(school: string): string?
	return if school == "Zephyr" then "Momentum" elseif school == "Verdant" then "Vitality" else nil
end

-- Words for one effect. Every Effect kind must have a branch (SpellDetails.spec checks).
function SpellDetails.effectLine(effect: Effect, spell: Spell): string?
	local onEnemy = spell.targeting == "SingleEnemy" or spell.targeting == "AllEnemies"
	local who = if onEnemy then "it" else "they"
	if effect.kind == "Damage" then
		local text = `Damage {effect.min}-{effect.max}`
		if effect.afflictedBonus then
			text ..= ` (+{effect.afflictedBonus}% if it is burning, marked, frozen, stunned or weakened)`
		end
		return text
	elseif effect.kind == "Shield" then
		return `Shield {effect.amount} (shields stack up to {BattleRules.ShieldCap})`
	elseif effect.kind == "Burn" then
		return `Burn {effect.damagePerTurn} at the end of each round for {rounds(effect.turns)}`
	elseif effect.kind == "Heal" then
		return `Heal {effect.amount}`
	elseif effect.kind == "Freeze" then
		return `Freeze: {who} lose the next turn, then can't be frozen for {rounds(BattleRules.FreezeResistRounds)}`
	elseif effect.kind == "Charm" then
		return `Boost: {if onEnemy then "its" else "their"} next damaging spell +{effect.percent}%`
	elseif effect.kind == "Weaken" then
		return `Weaken: {if onEnemy then "its" else "their"} next damaging spell -{effect.percent}%`
	elseif effect.kind == "Dispel" then
		return "Dispel: breaks its shield and boost first"
	elseif effect.kind == "Trap" then
		return `Mark: the next spell damage it takes +{effect.percent}%`
	elseif effect.kind == "Taunt" then
		-- P8a2: "aim at them" (was "aim at they").
		return `Taunt: enemies' single-target spells must aim at {if onEnemy then "it" else "them"} {window(
			effect.rounds
		)}`
	elseif effect.kind == "Reflect" then
		return `Reflect: {BattleRules.ReflectPercent}% of each spell hit goes back to the attacker, up to {effect.amount}`
	elseif effect.kind == "Energy" then
		return `Energy +{effect.amount} now (up to the usual max)`
	elseif effect.kind == "Regen" then
		return `Regenerate {effect.healPerTurn} at the end of each round for {rounds(effect.turns)}`
	elseif effect.kind == "Interrupt" then
		return `Interrupt: {if onEnemy then "its" else "their"} next action this round fizzles`
	elseif effect.kind == "Revive" then
		return `Revive with {effect.percent}% health (once a battle each)`
	elseif effect.kind == "Cleanse" then
		return "Cleanse: removes burns, weakness and a freeze still to come"
	elseif effect.kind == "Haste" then
		return `Haste +{effect.amount} for {rounds(effect.rounds)}: acts sooner when initiative is on`
	elseif effect.kind == "Delay" then
		return `Delay -{effect.amount} for {rounds(effect.rounds)}: acts later when initiative is on`
	elseif effect.kind == "Evade" then
		return `Veil: the next single-target enemy spell at {if onEnemy then "it" else "them"} {window(effect.rounds)} misses (not charged attacks)`
	elseif effect.kind == "Deflect" then
		return `Deflect: the next single-target enemy spell at {if onEnemy then "it" else "them"} {window(effect.rounds)} hits another enemy instead`
	elseif effect.kind == "Bond" then
		return `Life Bond: {effect.percent}% of the spell damage they take goes to you, {window(effect.rounds)}`
	end
	return nil
end

-- P8a2: card words for one effect: the effect's name and numbers, no rules (the fighter details explain a status
-- once it is on someone). Every Effect kind must have a branch (SpellDetails.spec checks).
function SpellDetails.shortLine(effect: Effect, spell: Spell): string?
	local onEnemy = spell.targeting == "SingleEnemy" or spell.targeting == "AllEnemies"
	local its = if onEnemy then "its" else "their"
	if effect.kind == "Damage" then
		local text = `{effect.min}-{effect.max} damage`
		if effect.afflictedBonus then
			text ..= `, +{effect.afflictedBonus}% if afflicted`
		end
		return text
	elseif effect.kind == "Shield" then
		return `Shield {effect.amount}`
	elseif effect.kind == "Burn" then
		return `Burn {effect.damagePerTurn} × {rounds(effect.turns)}`
	elseif effect.kind == "Heal" then
		return `Heal {effect.amount}`
	elseif effect.kind == "Freeze" then
		return "Freeze: skips a turn"
	elseif effect.kind == "Charm" then
		return `Boost: next hit +{effect.percent}%`
	elseif effect.kind == "Weaken" then
		return `Weaken: next hit -{effect.percent}%`
	elseif effect.kind == "Dispel" then
		return "Breaks shield and boost"
	elseif effect.kind == "Trap" then
		return `Mark: takes +{effect.percent}% next`
	elseif effect.kind == "Taunt" then
		return `Taunt for {rounds(effect.rounds + 1)}`
	elseif effect.kind == "Reflect" then
		return `Reflect {BattleRules.ReflectPercent}%, up to {effect.amount}`
	elseif effect.kind == "Energy" then
		return `+{effect.amount} energy`
	elseif effect.kind == "Regen" then
		return `Regen {effect.healPerTurn} × {rounds(effect.turns)}`
	elseif effect.kind == "Interrupt" then
		return `Stops {its} next action`
	elseif effect.kind == "Revive" then
		return `Revive at {effect.percent}% health`
	elseif effect.kind == "Cleanse" then
		return "Cures burns, weakness, freeze"
	elseif effect.kind == "Haste" then
		return `Haste +{effect.amount} for {rounds(effect.rounds)}`
	elseif effect.kind == "Delay" then
		return `Delay -{effect.amount} for {rounds(effect.rounds)}`
	elseif effect.kind == "Evade" then
		return "Veil: dodges the next spell"
	elseif effect.kind == "Deflect" then
		return "Deflect the next spell"
	elseif effect.kind == "Bond" then
		return `Life Bond: you take {effect.percent}%`
	end
	return nil
end

local function has(spell: Spell, kind: string): boolean
	for _, effect in spell.effects do
		if effect.kind == kind then
			return true
		end
	end
	return false
end

local function damages(spell: Spell): boolean
	return has(spell, "Damage")
end

-- P7, P7b: which spells can set each reaction off, and which leave what it needs. Mirrors CombatRules (the trigger
-- school must match; setups go by effect). Every ReactionConfig entry needs both (SpellDetails.spec checks).
SpellDetails.Triggers = table.freeze({
	ThermalShatter = function(spell: Spell)
		return spell.school == "Glacier" and damages(spell)
	end,
	Overcharge = function(spell: Spell)
		return spell.school == "Tempest" and damages(spell)
	end,
	Stormguard = function(spell: Spell)
		return spell.school == "Tempest" and damages(spell)
	end,
	LivingBastion = function(spell: Spell)
		return spell.school == "Verdant" and has(spell, "Heal")
	end,
	Wildfire = function(spell: Spell)
		return spell.school == "Zephyr" and damages(spell)
	end,
	Thunderstorm = function(spell: Spell)
		return spell.school == "Tempest" and spell.targeting == "SingleEnemy" and damages(spell)
	end,
	SecondWind = function(spell: Spell)
		return spell.school == "Verdant" and (has(spell, "Heal") or has(spell, "Regen"))
	end,
} :: { [string]: (Spell) -> boolean })

SpellDetails.Setups = table.freeze({
	ThermalShatter = function(spell: Spell)
		return has(spell, "Burn")
	end,
	Overcharge = function(spell: Spell)
		return has(spell, "Burn")
	end,
	Stormguard = function(spell: Spell)
		return spell.school == "Glacier" and has(spell, "Shield")
	end,
	LivingBastion = function(spell: Spell)
		return spell.school == "Glacier" and has(spell, "Shield")
	end,
	Wildfire = function(spell: Spell)
		return has(spell, "Burn")
	end,
	Thunderstorm = function(spell: Spell)
		return has(spell, "Delay")
	end,
	SecondWind = function(spell: Spell)
		return (spell.momentum or 0) > 0
	end,
} :: { [string]: (Spell) -> boolean })

function SpellDetails.describe(spell: Spell, options: Options?): Details
	local header =
		`{spell.school} · {spell.cost} energy · {SpellDetails.TargetText[spell.targeting] or spell.targeting}`
	if options and options.initiative then
		local speed = SpellSpeed.label(spell)
		if speed then
			header ..= ` · {speed}`
		end
	end
	local lines = {}
	if spell.charge then
		table.insert(lines, `Winds up: lands {if spell.charge == 1 then "next round" else `in {spell.charge} rounds`}`)
	end
	for _, effect in spell.effects do
		local line = SpellDetails.effectLine(effect, spell)
		if line then
			table.insert(lines, line)
		end
	end
	local resource = resourceOf(spell.school)
	if spell.empower and resource then
		table.insert(lines, `Spends all your {resource}: +{spell.empower}% per charge`)
	end
	if spell.momentum then
		table.insert(lines, `Builds {spell.momentum} Momentum when it lands`)
	end
	local teamUps = {}
	for _, reaction in ReactionConfig.All do
		local trigger, setup = SpellDetails.Triggers[reaction.id], SpellDetails.Setups[reaction.id]
		if trigger and trigger(spell) then
			table.insert(teamUps, `Sets off {reaction.displayName} with an ally's {reaction.setup}`)
		elseif setup and setup(spell) then
			table.insert(teamUps, `Sets up {reaction.displayName} for an ally's {reaction.trigger}`)
		end
	end
	return {
		title = spell.displayName,
		school = spell.school,
		header = header,
		lines = lines,
		teamUps = teamUps,
	}
end

-- P8a2: the card face (see Face).
function SpellDetails.face(spell: Spell, options: Options?): Face
	local header = `{spell.school} · {SpellDetails.ShortTarget[spell.targeting] or spell.targeting}`
	if options and options.initiative then
		local speed = SpellSpeed.label(spell)
		if speed then
			header ..= ` · {speed}`
		end
	end
	local lines = {}
	if spell.charge then
		table.insert(lines, if spell.charge == 1 then "Lands next round" else `Lands in {spell.charge} rounds`)
	end
	for _, effect in spell.effects do
		local line = SpellDetails.shortLine(effect, spell)
		if line then
			table.insert(lines, line)
		end
	end
	local resource = resourceOf(spell.school)
	if spell.empower and resource then
		table.insert(lines, `Spends {resource}: +{spell.empower}% each`)
	end
	if spell.momentum then
		table.insert(lines, `+{spell.momentum} Momentum`)
	end
	local setsOff, setsUp = {}, {}
	for _, reaction in ReactionConfig.All do
		local trigger, setup = SpellDetails.Triggers[reaction.id], SpellDetails.Setups[reaction.id]
		if trigger and trigger(spell) then
			table.insert(setsOff, reaction.displayName)
		elseif setup and setup(spell) then
			table.insert(setsUp, reaction.displayName)
		end
	end
	local teamUps = {}
	if #setsOff > 0 then
		table.insert(teamUps, "Sets off: " .. table.concat(setsOff, ", "))
	end
	if #setsUp > 0 then
		table.insert(teamUps, "Sets up: " .. table.concat(setsUp, ", "))
	end
	return { header = header, lines = lines, teamUps = teamUps }
end

return table.freeze(SpellDetails)
