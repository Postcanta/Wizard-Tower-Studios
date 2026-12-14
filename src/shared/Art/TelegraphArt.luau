--!strict
-- A batch 7: how enemy plans read on screen. Owner: A. Pure data and logic, no Instances, so tests cover it.
-- While players plan, every enemy's chosen actions (the snapshot's telegraphs) show in the arena: a marker on each
-- target in the spell's school color, shaped by what the action will do (an intent), with a thin aim line back to
-- the enemy (TelegraphFx draws them). The same intents give the enemy row's telegraph chip its icon.
--
-- Intents: Charge (a charged attack: winding up, or landing this round), Hex (hurts and curses: weakens, marks,
-- freezes, stuns, dispels or slows), Attack (damage or burns), Heal (health back, regrowth, revive, cleanse) and Ward
-- (shields and every other help for its own side).

local CombatTypes = require("../CombatTypes")
local ReactionConfig = require("../Spells/ReactionConfig")
local SpellConfig = require("../Spells/SpellConfig")

type BattleSnapshot = CombatTypes.BattleSnapshot
type Participant = CombatTypes.ParticipantPublic

export type Intent = "Charge" | "Hex" | "Attack" | "Heal" | "Ward"

export type Marker = {
	key: string, -- stable while the plan stands: caster, action, target
	casterId: string,
	targetId: string,
	intent: Intent,
	school: string,
	spellId: string,
	urgent: boolean, -- a charged attack landing this round
	rounds: number?, -- a charge still winding up: rounds until it lands
	stack: number, -- 1 for the first marker on this target, 2 for the next...
	stacks: number, -- markers on this target in all
}

export type Callout = {
	text: string,
	colors: { string }, -- Palette names: the two schools of a team-up, or the boss's
	style: "TeamUp" | "Solo" | "Enemy" | "Boss", -- P10p: Solo (elemental, a caster's own setup) and Enemy reactions
}

local TelegraphArt = {}

TelegraphArt.MaxPerTarget = 3 -- markers drawn on one target at once (the HUD lists them all)

-- The icon (StatusIcons key) for each intent.
TelegraphArt.Icons = table.freeze({
	Charge = "Charging",
	Hex = "IntentHex",
	Attack = "IntentAttack",
	Heal = "IntentHeal",
	Ward = "IntentWard",
} :: { [Intent]: string })

local HEX: { [string]: boolean } =
	{ Weaken = true, Trap = true, Freeze = true, Interrupt = true, Dispel = true, Delay = true }
local HARM: { [string]: boolean } = { Damage = true, Burn = true }
local MEND: { [string]: boolean } = { Heal = true, Regen = true, Revive = true, Cleanse = true }

-- What a spell will do, as an intent. `charged`: it is a charged attack going off this round.
function TelegraphArt.intentOf(spell: SpellConfig.Spell, charged: boolean?): Intent
	if charged or spell.charge then
		return "Charge"
	end
	local harms, hexes, mends = false, false, false
	for _, effect in spell.effects do
		harms = harms or HARM[effect.kind] == true
		hexes = hexes or HEX[effect.kind] == true
		mends = mends or MEND[effect.kind] == true
	end
	if hexes then
		return "Hex"
	elseif harms then
		return "Attack"
	elseif mends then
		return "Heal"
	end
	return "Ward"
end

local function alive(p: Participant): boolean
	return p.health > 0
end

-- Who a planned spell will land on as things stand: every living foe or ally for spells on a whole side, else its
-- target while that target still stands.
local function targetsOf(snapshot: BattleSnapshot, caster: Participant, spell: SpellConfig.Spell, targetId: string)
	local ids: { string } = {}
	if spell.targeting == "AllEnemies" or spell.targeting == "AllAllies" then
		local foes = spell.targeting == "AllEnemies"
		for _, p in snapshot.participants do
			if alive(p) and (p.team ~= caster.team) == foes then
				table.insert(ids, p.id)
			end
		end
	else
		for _, p in snapshot.participants do
			if p.id == targetId and alive(p) then
				table.insert(ids, p.id)
			end
		end
	end
	return ids
end

-- Every marker to show for a snapshot: only while players plan, only from enemies still standing. Markers on one
-- target are numbered in plan order (charges landing this round first).
function TelegraphArt.markers(snapshot: BattleSnapshot?): { Marker }
	local list: { Marker } = {}
	if not snapshot or snapshot.phase ~= "Planning" then
		return list
	end
	local function add(caster: Participant, spellId: string, index: number, targetId: string, charged: boolean)
		local spell = SpellConfig.ById[spellId]
		if not spell then
			return
		end
		local intent = TelegraphArt.intentOf(spell, charged)
		local charging = caster.charging
		for _, id in targetsOf(snapshot, caster, spell, targetId) do
			table.insert(list, {
				key = `{caster.id}:{index}:{spellId}:{id}`,
				casterId = caster.id,
				targetId = id,
				intent = intent,
				school = spell.school,
				spellId = spellId,
				urgent = charged,
				-- A charge winding up: rounds until it lands (one cast this round lands `charge` rounds on).
				rounds = if charged
					then nil
					elseif charging and charging.spellId == spellId and index == 0 then math.max(
						1,
						charging.landsRound - snapshot.round
					)
					elseif spell.charge then spell.charge
					else nil,
				stack = 0,
				stacks = 0,
			})
		end
	end
	for _, p in snapshot.participants do
		if p.kind == "Enemy" and alive(p) then
			local releasing = false
			for index, telegraph in p.intents or {} do
				releasing = releasing or telegraph.charged == true
				add(p, telegraph.spellId, index, telegraph.targetId, telegraph.charged == true)
			end
			-- A charge that lands in a later round still shows where it is aimed.
			if p.charging and not releasing then
				add(p, p.charging.spellId, 0, p.charging.targetId, false)
			end
		end
	end
	table.sort(list, function(a, b)
		if a.urgent ~= b.urgent then
			return a.urgent
		end
		return a.key < b.key
	end)
	local perTarget: { [string]: number } = {}
	for _, m in list do
		perTarget[m.targetId] = (perTarget[m.targetId] or 0) + 1
		m.stack = perTarget[m.targetId]
	end
	for _, m in list do
		m.stacks = perTarget[m.targetId]
	end
	return list
end

-- The HUD callout for a reaction, in its two schools' colors (P10p: an enemy's in the enemy's color, and named for
-- what it is: a team-up, an elemental reaction from one caster's own setup, or an enemy reaction).
function TelegraphArt.reaction(reaction: string, category: string?): Callout?
	local entry = ReactionConfig.ById[reaction]
	if not entry then
		return nil
	end
	if category == "Enemy" then
		return { text = `Enemy reaction! {entry.displayName}`, colors = { "Enemy", entry.trigger }, style = "Enemy" }
	elseif category == "Solo" then
		return { text = `Elemental! {entry.displayName}`, colors = { entry.trigger, entry.setup }, style = "Solo" }
	end
	return { text = `Team-up! {entry.displayName}`, colors = { entry.trigger, entry.setup }, style = "TeamUp" }
end

-- A team-up's callout (before P10p's categories).
function TelegraphArt.teamUp(reaction: string): Callout?
	return TelegraphArt.reaction(reaction, "TeamUp")
end

-- The school each boss's phases surge in (by enemy kind, phase 1 first); others surge in Tempest.
TelegraphArt.PhaseSchools = table.freeze({
	hollow_sentinel_boss = table.freeze({ "Verdant", "Tempest" }), -- the thicket wakes, then its fury
} :: { [string]: { string } })

function TelegraphArt.phaseSchool(enemyKind: string?, phase: number): string
	local list = if enemyKind then TelegraphArt.PhaseSchools[enemyKind] else nil
	return (list and list[math.clamp(phase, 1, #list)]) or "Tempest"
end

-- The HUD callout for a boss entering a phase.
function TelegraphArt.bossPhase(name: string, school: string?): Callout
	return { text = name, colors = { school or "Gold", "Gold" }, style = "Boss" }
end

return table.freeze(TelegraphArt)
