--!strict
-- P10p: when each reaction goes off, and its numbers. Owner: G. Shared by the server (CombatRules, which does what it
-- says) and the HUD (BattleState's previews), so a preview can never drift from the battle. ReactionConfig holds each
-- reaction's data (school, category, percent); this module only reads it. No Roblox calls.
--
-- The rules read a fighter through Fighter: the server's Participant has these fields, and the HUD builds them from a
-- snapshot (statuses carry who put each burn, shield and Delay there: CombatTypes.StatusEffect.sourceId).

local BattleRules = require("./BattleRules")
local ReactionConfig = require("./ReactionConfig")
local SpellConfig = require("./SpellConfig")

type Spell = SpellConfig.Spell

export type Burn = { damagePerTurn: number, turnsLeft: number, casterId: string?, fanned: boolean? }
export type Tempo = { casterId: string?, untilRound: number }
export type Fighter = {
	id: string,
	kind: string, -- "Player" | "Enemy"
	health: number,
	burns: { Burn },
	shield: number,
	shieldSchool: string?, -- the school of the last spell that added to the shield (P7)
	shieldCasterId: string?, -- and who cast it
	delay: Tempo?,
	momentum: number,
}

-- What a reaction did, or would do: who set it up, and how it counts.
export type Category = "Solo" | "TeamUp" | "Enemy"

local ReactionRules = {}

local function has(spell: Spell, kind: string): boolean
	for _, effect in spell.effects do
		if effect.kind == kind then
			return true
		end
	end
	return false
end

-- A spell with a Damage or Burn effect (CombatRules' "deals damage": charm, weakness and Stormguard ride on it).
function ReactionRules.dealsDamage(spell: Spell): boolean
	return has(spell, "Damage") or has(spell, "Burn")
end

-- `amount` with `percent` more, rounded down, never below zero (CombatRules' scaling).
function ReactionRules.scaled(amount: number, percent: number): number
	return math.max(0, math.floor(amount * (1 + percent / 100)))
end

local function percentOf(id: string): number
	return ReactionConfig.ById[id].percent
end

-- Which spells can set each reaction off (by the spell's school and effects; who casts it is checked apart).
ReactionRules.Triggers = table.freeze({
	ThermalShatter = function(spell: Spell)
		return spell.school == "Glacier" and has(spell, "Damage")
	end,
	Overcharge = function(spell: Spell)
		return spell.school == "Tempest" and has(spell, "Damage")
	end,
	Stormguard = function(spell: Spell)
		return spell.school == "Tempest" and ReactionRules.dealsDamage(spell)
	end,
	LivingBastion = function(spell: Spell)
		return spell.school == "Verdant" and has(spell, "Heal")
	end,
	Wildfire = function(spell: Spell)
		return spell.school == "Zephyr" and has(spell, "Damage")
	end,
	Thunderstorm = function(spell: Spell)
		return spell.school == "Tempest" and spell.targeting == "SingleEnemy" and has(spell, "Damage")
	end,
	SecondWind = function(spell: Spell)
		return spell.school == "Verdant" and (has(spell, "Heal") or has(spell, "Regen"))
	end,
} :: { [string]: (Spell) -> boolean })

-- Which spells leave what each reaction needs.
ReactionRules.Setups = table.freeze({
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

-- Whether `caster` casting `spell` can set off reaction `id` at all (its school and effects, and enemies only for the
-- reactions that allow them).
function ReactionRules.canSetOff(id: string, caster: Fighter, spell: Spell): boolean
	local entry = ReactionConfig.ById[id]
	local trigger = ReactionRules.Triggers[id]
	return entry ~= nil and trigger ~= nil and trigger(spell) and (entry.enemies or caster.kind == "Player")
end

-- Whether a burn counts toward reaction `id` for `caster`: Thermal Shatter takes every burn; Overcharge and Wildfire
-- only someone else's (and Wildfire only one not fanned yet).
function ReactionRules.burnCounts(id: string, caster: Fighter, burn: Burn): boolean
	if id == "ThermalShatter" then
		return true
	elseif id == "Overcharge" then
		return burn.casterId ~= caster.id
	elseif id == "Wildfire" then
		return burn.casterId ~= caster.id and not burn.fanned
	end
	return false
end

-- The distinct casters of the burns that count toward `id` (who set it up).
function ReactionRules.burnSetters(id: string, caster: Fighter, target: Fighter): { string }
	local ids, seen = {}, {}
	for _, burn in target.burns do
		local by = burn.casterId
		if by and not seen[by] and ReactionRules.burnCounts(id, caster, burn) then
			seen[by] = true
			table.insert(ids, by)
		end
	end
	return ids
end

-- Thermal Shatter on `target`: the burst (nil if it doesn't go off). Every burn ends.
function ReactionRules.shatter(caster: Fighter, spell: Spell, target: Fighter): number?
	if not ReactionRules.canSetOff("ThermalShatter", caster, spell) or #target.burns == 0 or target.health <= 0 then
		return nil
	end
	local left = 0
	for _, burn in target.burns do
		left += burn.damagePerTurn * burn.turnsLeft
	end
	return math.floor(left * percentOf("ThermalShatter") / 100)
end

-- Overcharge on `target`: one tick of each burn that counts (0 if none, or if it can't go off). Each of those burns
-- then loses a turn (CombatRules does that).
function ReactionRules.overchargeTicks(caster: Fighter, spell: Spell, target: Fighter): number
	if not ReactionRules.canSetOff("Overcharge", caster, spell) or target.health <= 0 then
		return 0
	end
	local ticks = 0
	for _, burn in target.burns do
		if ReactionRules.burnCounts("Overcharge", caster, burn) then
			ticks += burn.damagePerTurn
		end
	end
	return ticks
end

function ReactionRules.overchargeBurst(ticks: number): number
	return math.floor(ticks * percentOf("Overcharge") / 100)
end

-- Wildfire: whether it can go off on `target` (each burn that counts is then fanned to ReactionRules.fanned).
function ReactionRules.wildfire(caster: Fighter, spell: Spell, target: Fighter): boolean
	return ReactionRules.canSetOff("Wildfire", caster, spell) and target.health > 0
end

-- A burn's damage per turn once fanned.
function ReactionRules.fanned(damagePerTurn: number): number
	return ReactionRules.scaled(damagePerTurn, percentOf("Wildfire"))
end

-- Thunderstorm: whether a hit from `caster` on `target` arcs (a Delay someone else put there, from the moment it
-- lands: in the round it was cast too).
function ReactionRules.thunderstorm(caster: Fighter, spell: Spell, target: Fighter, round: number): boolean
	local slowed = target.delay
	return ReactionRules.canSetOff("Thunderstorm", caster, spell)
		and slowed ~= nil
		and slowed.untilRound >= round
		and slowed.casterId ~= nil
		and slowed.casterId ~= caster.id
end

-- The arc to each other living foe, from the hit (health lost and shield absorbed).
function ReactionRules.arc(hit: number): number
	return math.floor(hit * percentOf("Thunderstorm") / 100)
end

-- Stormguard: the percent added to the damage of this whole spell (0 if it doesn't go off).
function ReactionRules.stormguard(caster: Fighter, spell: Spell): number
	if
		ReactionRules.canSetOff("Stormguard", caster, spell)
		and caster.shield > 0
		and caster.shieldSchool == ReactionConfig.ById.Stormguard.setup
		and caster.shieldCasterId ~= caster.id
	then
		return percentOf("Stormguard")
	end
	return 0
end

-- Living Bastion: whether a heal from `caster` on `target` thickens its shield.
function ReactionRules.livingBastion(caster: Fighter, spell: Spell, target: Fighter): boolean
	return ReactionRules.canSetOff("LivingBastion", caster, spell)
		and target.shield > 0
		and target.shieldSchool == ReactionConfig.ById.LivingBastion.setup
		and target.shieldCasterId ~= caster.id
end

-- The shield after Living Bastion adds its share of `heal` (the whole heal, before the health cap).
function ReactionRules.bastionShield(shield: number, heal: number): number
	return math.min(BattleRules.ShieldCap, shield + math.floor(heal * percentOf("LivingBastion") / 100))
end

-- Second Wind: the percent more a heal or regeneration from `caster` gives `target` (0 if it doesn't go off).
function ReactionRules.secondWind(caster: Fighter, spell: Spell, target: Fighter): number
	if
		ReactionRules.canSetOff("SecondWind", caster, spell)
		and target.id ~= caster.id
		and target.kind == "Player"
		and target.momentum > 0
	then
		return percentOf("SecondWind")
	end
	return 0
end

-- How a reaction that went off counts: an enemy's, a caster's own setup alone (Elemental), or a team-up.
-- `setters`: who set it up (anyone; the caster is left out of `partners`).
function ReactionRules.classify(caster: Fighter, setters: { string }): (Category, { string })
	local partners = {}
	for _, id in setters do
		if id ~= caster.id and not table.find(partners, id) then
			table.insert(partners, id)
		end
	end
	if caster.kind ~= "Player" then
		return "Enemy", partners
	end
	return if #partners == 0 then "Solo" else "TeamUp", partners
end

-- ---------------------------------------------------------------------------------------------------------------
-- Previews (HUD): what a spell would set off on a target if it were cast now, with its numbers where they are sure.

export type Preview = {
	id: string,
	category: Category,
	partners: { string }, -- who set it up (not the caster)
	amount: number?, -- sure now: a burst, a shield added, extra healing, extra burn damage over the burns' rest
	min: number?, -- rolled: a share of the spell's own roll (before boosts and school strengths): about this much
	max: number?,
	foes: number?, -- Thunderstorm: how many other foes the arc reaches
}

local function rolls(spell: Spell, kind: string): (number, number)
	local low, high = 0, 0
	for _, effect in spell.effects do
		local e = effect :: any
		if e.kind == kind then
			if kind == "Damage" then
				low += e.min
				high += e.max
			elseif kind == "Heal" then
				low += e.amount
				high += e.amount
			elseif kind == "Regen" then
				low += e.healPerTurn * e.turns
				high += e.healPerTurn * e.turns
			end
		end
	end
	return low, high
end

-- The reactions `caster` would set off by casting `spell` at `target` now. `otherFoes`: how many other living foes
-- the target has (Thunderstorm's arcs). In registry order.
function ReactionRules.preview(
	caster: Fighter,
	spell: Spell,
	target: Fighter,
	round: number,
	otherFoes: number
): { Preview }
	local out: { Preview } = {}
	local function add(id: string, setters: { string }, fields: { [string]: any }?)
		local category, partners = ReactionRules.classify(caster, setters)
		local p: any = { id = id, category = category, partners = partners }
		for k, v in fields or {} do
			p[k] = v
		end
		table.insert(out, p :: Preview)
	end
	for _, entry in ReactionConfig.All do
		local id = entry.id
		if id == "Stormguard" then
			local percent = ReactionRules.stormguard(caster, spell)
			if percent > 0 then
				local low, high = rolls(spell, "Damage")
				add(id, { caster.shieldCasterId :: string }, {
					min = math.floor(low * percent / 100),
					max = math.floor(high * percent / 100),
				})
			end
		elseif id == "ThermalShatter" then
			local burst = ReactionRules.shatter(caster, spell, target)
			if burst then
				add(id, ReactionRules.burnSetters(id, caster, target), { amount = burst })
			end
		elseif id == "Overcharge" then
			local ticks = ReactionRules.overchargeTicks(caster, spell, target)
			if ticks > 0 then
				add(
					id,
					ReactionRules.burnSetters(id, caster, target),
					{ amount = ReactionRules.overchargeBurst(ticks) }
				)
			end
		elseif id == "Wildfire" then
			if ReactionRules.wildfire(caster, spell, target) then
				local extra = 0
				for _, burn in target.burns do
					if ReactionRules.burnCounts(id, caster, burn) then
						extra += (ReactionRules.fanned(burn.damagePerTurn) - burn.damagePerTurn) * burn.turnsLeft
					end
				end
				if extra > 0 then
					add(id, ReactionRules.burnSetters(id, caster, target), { amount = extra })
				end
			end
		elseif id == "Thunderstorm" then
			if otherFoes > 0 and ReactionRules.thunderstorm(caster, spell, target, round) then
				local low, high = rolls(spell, "Damage")
				local delay = target.delay :: Tempo
				add(id, { delay.casterId :: string }, {
					min = ReactionRules.arc(low),
					max = ReactionRules.arc(high),
					foes = otherFoes,
				})
			end
		elseif id == "LivingBastion" then
			if ReactionRules.livingBastion(caster, spell, target) then
				local heal = rolls(spell, "Heal")
				heal = ReactionRules.scaled(heal, ReactionRules.secondWind(caster, spell, target))
				add(
					id,
					{ target.shieldCasterId :: string },
					{ amount = ReactionRules.bastionShield(target.shield, heal) - target.shield }
				)
			end
		elseif id == "SecondWind" then
			local percent = ReactionRules.secondWind(caster, spell, target)
			if percent > 0 then
				local extra = 0
				for _, effect in spell.effects do
					local e = effect :: any
					if e.kind == "Heal" then
						extra += ReactionRules.scaled(e.amount, percent) - e.amount
					elseif e.kind == "Regen" then
						extra += (ReactionRules.scaled(e.healPerTurn, percent) - e.healPerTurn) * e.turns
					end
				end
				add(id, { target.id }, { amount = extra })
			end
		end
	end
	return out
end

-- The reactions a spell could take part in, by role (for cards, the spellbook and teammates' plans).
function ReactionRules.roles(spell: Spell): ({ string }, { string })
	local setsOff, setsUp = {}, {}
	for _, entry in ReactionConfig.All do
		if ReactionRules.Triggers[entry.id](spell) then
			table.insert(setsOff, entry.id)
		elseif ReactionRules.Setups[entry.id](spell) then
			table.insert(setsUp, entry.id)
		end
	end
	return setsOff, setsUp
end

return table.freeze(ReactionRules)
