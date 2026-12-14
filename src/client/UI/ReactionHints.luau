--!strict
-- P10p: reaction hints for the battle HUD. Owner: U. Pure logic, no Instances. From the planning snapshot it works out
-- which reactions a spell would set off now (confirmed: the setup is already there) or could set off if a teammate's
-- chosen spell lands first (potential), what enemies' plans will set off on players, and what each teammate's chosen
-- spell sets up. Every rule and number comes from ReactionRules (the server's own rules) and ReactionConfig; this
-- module only words them.

local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local ReactionConfig = require("@game/ReplicatedStorage/Shared/Spells/ReactionConfig")
local ReactionRules = require("@game/ReplicatedStorage/Shared/Spells/ReactionRules")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type Snapshot = CombatTypes.BattleSnapshot
type ParticipantPublic = CombatTypes.ParticipantPublic
type Spell = SpellConfig.Spell
type Fighter = ReactionRules.Fighter

export type Status = "Ready" | "Potential"

export type Hint = {
	id: string, -- ReactionConfig id
	name: string,
	status: Status, -- Ready: its setup is there now; Potential: only if a teammate's chosen spell lands first
	category: ReactionRules.Category,
	targetId: string?, -- the target it would go off on (nil: the spell as a whole, Stormguard)
	line: string, -- one sentence: what it does, its estimate, and what it uses up
	chip: string, -- a few words for a row chip
}

export type CardHint = { status: Status, names: string, lines: { string } }

local ReactionHints = {}

-- The rules' view of every fighter in the snapshot (statuses carry who set up each burn, shield and Delay).
function ReactionHints.fighters(snapshot: Snapshot): { [string]: Fighter }
	local out: { [string]: Fighter } = {}
	for _, p in snapshot.participants do
		local f: Fighter = {
			id = p.id,
			kind = p.kind,
			health = p.health,
			burns = {},
			shield = 0,
			shieldSchool = nil,
			shieldCasterId = nil,
			delay = nil,
			momentum = 0,
		}
		for _, s in p.statuses do
			if s.kind == "Burn" then
				table.insert(f.burns, {
					damagePerTurn = s.amount,
					turnsLeft = s.turnsLeft or 1,
					casterId = s.sourceId,
					fanned = s.fanned,
				})
			elseif s.kind == "Shield" then
				f.shield += s.amount
				f.shieldSchool, f.shieldCasterId = s.school, s.sourceId
			elseif s.kind == "Delayed" then
				f.delay = { casterId = s.sourceId, untilRound = snapshot.round + (s.turnsLeft or 1) - 1 }
			elseif s.kind == "Momentum" then
				f.momentum = s.amount
			end
		end
		out[p.id] = f
	end
	return out
end

local function find(snapshot: Snapshot, id: string?): ParticipantPublic?
	for _, p in snapshot.participants do
		if p.id == id then
			return p
		end
	end
	return nil
end

local function nameOf(snapshot: Snapshot, myId: string?, id: string?): string
	if id == myId then
		return "you"
	end
	local p = find(snapshot, id)
	return if p then p.displayName else "someone"
end

-- "Ana", "Ana and Bo", "Ana, Bo and Cy".
local function names(snapshot: Snapshot, myId: string?, ids: { string }): string
	local list = {}
	for _, id in ids do
		table.insert(list, nameOf(snapshot, myId, id))
	end
	if #list <= 1 then
		return list[1] or ""
	end
	return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- What the reaction would do, in words (its numbers from the preview).
function ReactionHints.effectText(p: ReactionRules.Preview): string
	local id = p.id
	if id == "ThermalShatter" or id == "Overcharge" then
		return `{p.amount} damage at once`
	elseif id == "Wildfire" then
		return `+{p.amount} burn damage over the rest of its burns`
	elseif id == "Thunderstorm" then
		local each = if p.foes == 1 then "the other foe" else `each of {p.foes} other foes`
		return `about {p.min}-{p.max} to {each}`
	elseif id == "Stormguard" then
		return `about +{p.min}-{p.max} damage on this spell`
	elseif id == "LivingBastion" then
		return `+{p.amount} shield`
	elseif id == "SecondWind" then
		return `+{p.amount} healing`
	end
	return ""
end

local function chipText(p: ReactionRules.Preview): string
	local name = ReactionConfig.ById[p.id].displayName
	if p.amount then
		return `{name} +{p.amount}`
	elseif p.min then
		return `{name} ~{p.min}-{p.max}`
	end
	return name
end

-- "Team-up with Ana", "Elemental", "Enemy reaction".
function ReactionHints.categoryText(snapshot: Snapshot, myId: string?, category: string, partners: { string }): string
	if category == "Enemy" then
		return "Enemy reaction"
	elseif category == "Solo" then
		return "Elemental, your own setup"
	end
	return if #partners > 0 then `Team-up with {names(snapshot, myId, partners)}` else "Team-up"
end

local function confirmed(snapshot: Snapshot, myId: string?, p: ReactionRules.Preview, targetId: string?): Hint
	local entry = ReactionConfig.ById[p.id]
	return {
		id = p.id,
		name = entry.displayName,
		status = "Ready",
		category = p.category,
		targetId = targetId,
		line = `{entry.displayName} ({ReactionHints.categoryText(snapshot, myId, p.category, p.partners)}): `
			.. `{ReactionHints.effectText(p)}; {entry.uses}.`,
		chip = chipText(p),
	}
end

-- The living fighters a spell from `caster` would reach aimed at `targetId`, or could take (nil): an all-enemy spell
-- reaches every living enemy whatever the aim. Fallen allies (revives) set nothing off.
local function reached(
	snapshot: Snapshot,
	caster: ParticipantPublic,
	spell: Spell,
	targetId: string?
): { ParticipantPublic }
	local out = {}
	local all = spell.targeting == "AllEnemies" or spell.targeting == "AllAllies"
	local allies = spell.targeting == "SingleAlly" or spell.targeting == "AllAllies"
	for _, p in snapshot.participants do
		if p.health > 0 and (p.team == caster.team) == allies and (all or targetId == nil or p.id == targetId) then
			table.insert(out, p)
		end
	end
	return out
end

-- Living foes of `target`'s side other than `target` (Thunderstorm's arcs).
local function otherFoes(snapshot: Snapshot, target: ParticipantPublic): number
	local n = 0
	for _, p in snapshot.participants do
		if p.team == target.team and p.id ~= target.id and p.health > 0 then
			n += 1
		end
	end
	return n
end

-- Whether a teammate's planned spell leaves reaction `id`'s setup where `caster` casting at `target` needs it.
local function plannedSetup(
	id: string,
	planner: ParticipantPublic,
	planSpell: Spell,
	plan: CombatTypes.PlannedCast,
	caster: ParticipantPublic,
	target: ParticipantPublic
): boolean
	if not ReactionRules.Setups[id](planSpell) then
		return false
	end
	local everyone = planSpell.targeting == "AllEnemies" or planSpell.targeting == "AllAllies"
	if id == "Stormguard" then -- a shield on the caster
		return plan.targetId == caster.id or (everyone and planner.team == caster.team)
	elseif id == "SecondWind" then -- Momentum lands on the one who cast the Zephyr spell
		return target.id == planner.id
	end
	-- Burns and Delays on the target; a Living Bastion shield on the healed one.
	return plan.targetId == target.id
		or (everyone and (planSpell.targeting == "AllEnemies") == (target.team ~= planner.team))
end

-- Reactions `spell` from me would set off now, or could if a teammate's chosen spell lands first, aimed at
-- `targetId` (nil: every target it could take). Confirmed ones carry their numbers.
function ReactionHints.forSpell(snapshot: Snapshot, myId: string, spell: Spell, targetId: string?): { Hint }
	local hints: { Hint } = {}
	local mine = find(snapshot, myId)
	if not mine or snapshot.phase ~= "Planning" then
		return hints
	end
	local fighters = ReactionHints.fighters(snapshot)
	local caster = fighters[myId]
	local targets = if spell.targeting == "FallenAlly" then {} else reached(snapshot, mine, spell, targetId)
	local readySeen: { [string]: boolean } = {}
	for _, target in targets do
		for _, p in
			ReactionRules.preview(caster, spell, fighters[target.id], snapshot.round, otherFoes(snapshot, target))
		do
			local key = if p.id == "Stormguard" then p.id else `{p.id}|{target.id}`
			if not readySeen[key] then
				readySeen[key] = true
				table.insert(hints, confirmed(snapshot, myId, p, if p.id == "Stormguard" then nil else target.id))
			end
		end
	end
	-- Potential: a teammate's chosen spell sets it up, and (in the player-first order) they act before me.
	for _, planner in snapshot.participants do
		local plan = planner.plan
		local planSpell = if plan then SpellConfig.get(plan.spellId) else nil
		if plan and planSpell and planner.id ~= myId and planner.kind == "Player" and planner.health > 0 then
			local before = snapshot.initiative == true or planner.slot < mine.slot
			for _, entry in ReactionConfig.All do
				if before and ReactionRules.canSetOff(entry.id, caster, spell) then
					for _, target in targets do
						local key = if entry.id == "Stormguard" then entry.id else `{entry.id}|{target.id}`
						if not readySeen[key] and plannedSetup(entry.id, planner, planSpell, plan, mine, target) then
							readySeen[key] = true
							local order = if snapshot.initiative
								then `if {planner.displayName}'s {planSpell.displayName} goes first`
								else `{planner.displayName}'s {planSpell.displayName} lands first`
							local where = if entry.id == "Stormguard"
								then ""
								else ` on {nameOf(snapshot, myId, target.id)}`
							table.insert(hints, {
								id = entry.id,
								name = entry.displayName,
								status = "Potential",
								category = "TeamUp",
								targetId = if entry.id == "Stormguard" then nil else target.id,
								line = `{entry.displayName} (team-up, possible{where}): {order}. {ReactionConfig.sentence(
									entry
								)}`,
								chip = `Maybe {entry.displayName}`,
							})
						end
					end
				end
			end
		end
	end
	return hints
end

-- The card's highlight: Ready if any reaction is set up now, else Potential if one could be; nil for none.
function ReactionHints.card(hints: { Hint }): CardHint?
	if #hints == 0 then
		return nil
	end
	local status: Status = "Potential"
	local list, seen, lines = {}, {}, {}
	for _, h in hints do
		if h.status == "Ready" then
			status = "Ready"
		end
	end
	for _, h in hints do
		if h.status == status and not seen[h.name] then
			seen[h.name] = true
			table.insert(list, h.name)
		end
		table.insert(lines, h.line)
	end
	return { status = status, names = table.concat(list, ", "), lines = lines }
end

-- A teammate's chosen spell, in words: "Kindle at Thornling".
function ReactionHints.planText(snapshot: Snapshot, myId: string?, p: ParticipantPublic): string?
	local plan = p.plan
	local spell = if plan then SpellConfig.get(plan.spellId) else nil
	if not plan or not spell then
		return nil
	end
	if spell.targeting == "AllEnemies" then
		return `{spell.displayName} at every enemy`
	elseif spell.targeting == "AllAllies" then
		return `{spell.displayName} on the whole team`
	end
	return `{spell.displayName} at {nameOf(snapshot, myId, plan.targetId)}`
end

-- What a teammate's chosen spell sets up for my hand: "Sets up Overcharge for your Chain Surge".
function ReactionHints.planHelps(_snapshot: Snapshot, myId: string, p: ParticipantPublic, hand: { Spell }): { string }
	local out = {}
	local plan = p.plan
	local planSpell = if plan then SpellConfig.get(plan.spellId) else nil
	if not plan or not planSpell or p.id == myId then
		return out
	end
	local _, setsUp = ReactionRules.roles(planSpell)
	for _, id in setsUp do
		local mine = {}
		for _, spell in hand do
			if ReactionRules.Triggers[id](spell) and not table.find(mine, spell.displayName) then
				table.insert(mine, spell.displayName)
			end
		end
		local name = ReactionConfig.ById[id].displayName
		if #mine > 0 then
			table.insert(out, `Sets up {name} for your {table.concat(mine, ", ")}`)
		else
			table.insert(out, `Sets up {name} for a {ReactionConfig.ById[id].trigger} spell`)
		end
	end
	return out
end

-- What enemies' plans this round will set off on players (enemy reactions), by target.
function ReactionHints.enemyThreats(snapshot: Snapshot, myId: string?): { [string]: { Hint } }
	local out: { [string]: { Hint } } = {}
	if snapshot.phase ~= "Planning" then
		return out
	end
	local fighters = ReactionHints.fighters(snapshot)
	for _, enemy in snapshot.participants do
		for _, intent in enemy.intents or {} do
			local spell = SpellConfig.get(intent.spellId)
			local target = find(snapshot, intent.targetId)
			if spell and target and target.health > 0 then
				for _, p in ReactionRules.preview(fighters[enemy.id], spell, fighters[target.id], snapshot.round, 0) do
					local entry = ReactionConfig.ById[p.id]
					local list = out[target.id] or {}
					out[target.id] = list
					table.insert(list, {
						id = p.id,
						name = entry.displayName,
						status = "Ready",
						category = "Enemy",
						targetId = target.id,
						line = `Enemy reaction coming: {enemy.displayName}'s {spell.displayName} sets off {entry.displayName} on `
							.. `{nameOf(snapshot, myId, target.id)}: {ReactionHints.effectText(p)}; {entry.uses}.`,
						chip = `Enemy: {chipText(p)}`,
					})
				end
			end
		end
	end
	return out
end

return table.freeze(ReactionHints)
