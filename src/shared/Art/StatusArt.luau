--!strict
-- A batch 6: the status framework's registry. Owner: A. Pure data and logic, no Instances, so tests cover it.
-- Every lasting status has one shape wherever it comes from (StatusFx draws it on the fighter), worn in the skin of
-- the school whose spell placed it: its colors, material, motes and motion. A new status needs an entry in
-- `Statuses` and a shape in StatusFx; a new school needs a `Skins` entry (and gets a plain skin until it has one).
--
-- Lasting auras stay quiet (spells are the spectacle). Each status sits in one layer of the fighter: Feet (on the
-- dais), Body (round the figure), Crown (over the head, in up to `CrownSlots` slots) or Orbit (charges circling
-- them). When several are on one fighter, the lower `rank` stays loud and the rest go quiet (StatusFx).
--
-- `notes` reads a round's events for what the screen cannot see in the statuses themselves: which school placed
-- each status, and how one ended: Used (spent doing its job), Broken (dispelled, cleansed, shattered) or, when
-- no event says, Expired (it ran out).

local CombatTypes = require("../CombatTypes")
local SpellConfig = require("../Spells/SpellConfig")

type PresentationEvent = CombatTypes.PresentationEvent

export type Layer = "Feet" | "Body" | "Crown" | "Orbit"
export type Family = "Boon" | "Bane" | "Ward" | "Charge" | "Boss"
export type Ending = "Used" | "Broken" | "Expired"

export type Info = {
	layer: Layer,
	rank: number, -- 1 is read first: decluttering keeps the lowest ranks loud
	school: string, -- the skin when the screen doesn't know who placed it
	family: Family,
	always: boolean?, -- shows with amount 0 (statuses whose amount means nothing)
}

export type Skin = {
	color: string, -- Palette names
	glow: string,
	accent: string,
	material: string, -- Enum.Material name for the solid pieces (glowing pieces stay Neon)
	mote: string, -- VfxKit.Textures key for its particles
	piece: string, -- VfxKit.MeshSizes key for its small pieces (flames, shards, petals...)
	motion: "Rise" | "Sink" | "Jitter" | "Sway" | "Swirl", -- how its motes and pieces move
}

export type Note = {
	targetId: string,
	status: string,
	what: "Applied" | Ending,
	school: string?, -- Applied: the school of the spell that placed it, when there was one
}

local StatusArt = {}

StatusArt.CrownSlots = 3 -- statuses shown over one head at once (the HUD lists them all)
StatusArt.LoudBody = 3 -- statuses round one body shown in full; the rest go quiet

StatusArt.Statuses = table.freeze({
	-- A batch 7: a charged attack winding up (not a status on the server: StatusFx reads it from `charging`). Its amount
	-- is the rounds until it lands (0: this round).
	Charging = { layer = "Body", rank = 0, school = "Tempest", family = "Boss", always = true },
	Freeze = { layer = "Body", rank = 1, school = "Glacier", family = "Bane", always = true },
	Interrupt = { layer = "Crown", rank = 2, school = "Tempest", family = "Bane", always = true },
	Vulnerable = { layer = "Body", rank = 3, school = "Tempest", family = "Boss" },
	Taunt = { layer = "Crown", rank = 4, school = "Glacier", family = "Boon", always = true },
	Shield = { layer = "Body", rank = 5, school = "Glacier", family = "Ward" },
	Evade = { layer = "Body", rank = 6, school = "Zephyr", family = "Ward", always = true },
	Deflect = { layer = "Body", rank = 7, school = "Zephyr", family = "Ward", always = true },
	Guarded = { layer = "Body", rank = 8, school = "Tempest", family = "Boss" },
	Reflect = { layer = "Body", rank = 9, school = "Glacier", family = "Ward" },
	Burn = { layer = "Feet", rank = 10, school = "Ember", family = "Bane" },
	Mark = { layer = "Crown", rank = 11, school = "Ember", family = "Bane" },
	Weakness = { layer = "Crown", rank = 12, school = "Tempest", family = "Bane" },
	Charm = { layer = "Crown", rank = 13, school = "Ember", family = "Boon" },
	Storm = { layer = "Crown", rank = 14, school = "Tempest", family = "Boss" },
	Bond = { layer = "Body", rank = 15, school = "Verdant", family = "Boon" },
	Regen = { layer = "Body", rank = 16, school = "Verdant", family = "Boon" },
	Hasted = { layer = "Feet", rank = 17, school = "Zephyr", family = "Boon" },
	Delayed = { layer = "Feet", rank = 18, school = "Zephyr", family = "Bane" },
	Momentum = { layer = "Orbit", rank = 19, school = "Zephyr", family = "Charge" },
	Vitality = { layer = "Orbit", rank = 20, school = "Verdant", family = "Charge" },
	Focused = { layer = "Feet", rank = 21, school = "Verdant", family = "Boon", always = true }, -- P16
} :: { [string]: Info })

-- The statuses in rank order.
StatusArt.Order = (function(): { string }
	local order = {}
	for kind in StatusArt.Statuses do
		table.insert(order, kind)
	end
	table.sort(order, function(a, b)
		return StatusArt.Statuses[a].rank < StatusArt.Statuses[b].rank
	end)
	return table.freeze(order)
end)()

StatusArt.Skins = table.freeze({
	Ember = {
		color = "Ember",
		glow = "EmberGlow",
		accent = "Gold",
		material = "Neon",
		mote = "Fire",
		piece = "Flame",
		motion = "Rise",
	},
	Glacier = {
		color = "Glacier",
		glow = "GlacierGlow",
		accent = "Frost",
		material = "Glass",
		mote = "Spark",
		piece = "Shard",
		motion = "Sink",
	},
	Tempest = {
		color = "Tempest",
		glow = "TempestGlow",
		accent = "Parchment",
		material = "Neon",
		mote = "Spark",
		piece = "Shard",
		motion = "Jitter",
	},
	Verdant = {
		color = "Verdant",
		glow = "VerdantGlow",
		accent = "Gold",
		material = "SmoothPlastic",
		mote = "Spark",
		piece = "Petal",
		motion = "Sway",
	},
	Zephyr = {
		color = "Zephyr",
		glow = "ZephyrGlow",
		accent = "Parchment",
		material = "Neon",
		mote = "Spark",
		piece = "Petal",
		motion = "Swirl",
	},
} :: { [string]: Skin })

-- A school with no skin yet wears this one, in its own colors.
function StatusArt.skinOf(school: string): Skin
	local skin = StatusArt.Skins[school]
	if skin then
		return skin
	end
	return {
		color = school,
		glow = school .. "Glow",
		accent = "Parchment",
		material = "Neon",
		mote = "Spark",
		piece = "Shard",
		motion = "Rise",
	}
end

-- Whether a status in a snapshot is on (Freeze, Taunt and the wards have no amount; the others show while it is
-- above 0).
function StatusArt.shows(status: CombatTypes.StatusEffect): boolean
	local info = StatusArt.Statuses[status.kind]
	return info ~= nil and (info.always == true or status.amount > 0)
end

-- Whether a spell spends its caster's charm and weakness: it deals damage or burns (as CombatRules counts it).
function StatusArt.dealsDamage(spell: SpellConfig.Spell): boolean
	for _, effect in spell.effects do
		if effect.kind == "Damage" or effect.kind == "Burn" then
			return true
		end
	end
	return false
end

local function schoolOf(spellId: string?): string?
	local spell = if spellId then SpellConfig.ById[spellId] else nil
	return if spell then spell.school else nil
end

-- What a round's events say about statuses, in order. A status ending with no note simply ran out (Expired).
function StatusArt.notes(events: { PresentationEvent }): { Note }
	local notes: { Note } = {}
	local school: string? = nil -- the school of the spell being cast
	local function note(targetId: string, status: string, what: any, from: string?)
		table.insert(notes, { targetId = targetId, status = status, what = what, school = from })
	end
	for _, event in events do
		if event.kind == "SpellCast" then
			school = schoolOf(event.spellId)
			local spell = SpellConfig.ById[event.spellId]
			if spell and spell.charge then
				-- A batch 7: a charged spell is cast only when its charge goes off (it winds up with ChargeStarted).
				note(event.casterId, "Charging", "Used")
			end
			if spell and StatusArt.dealsDamage(spell) then
				-- G29: a damaging spell uses up its caster's charm (and weakness).
				note(event.casterId, "Charm", "Used")
				note(event.casterId, "Weakness", "Used")
			end
		elseif event.kind == "StatusApplied" then
			local resisted = (event.status == "Freeze" or event.status == "Interrupt") and event.turns == 0
			if not resisted then
				note(event.targetId, event.status, "Applied", school)
			end
		elseif event.kind == "ShieldGained" then
			note(event.targetId, "Shield", "Applied", school)
		elseif event.kind == "Damage" and event.absorbed > 0 then
			note(event.targetId, "Shield", "Broken") -- only read if this hit took the last of it
		elseif event.kind == "StatusTick" then
			if
				event.status == "Evade"
				or event.status == "Deflect"
				or event.status == "Interrupt"
				or event.status == "Mark"
				or event.status == "Reflect"
				or event.status == "Momentum"
				or event.status == "Vitality"
				or event.status == "Focused" -- P16: used up shrugging off an interrupt
				or event.status == "Storm"
			then
				note(event.targetId, event.status, "Used")
			end
		elseif event.kind == "ChargeStarted" then
			note(event.casterId, "Charging", "Applied", schoolOf(event.spellId))
		elseif event.kind == "ChargeBroken" then
			note(event.casterId, "Charging", "Broken")
		elseif event.kind == "Dispelled" then
			note(event.targetId, "Shield", "Broken")
			note(event.targetId, "Charm", "Broken")
		elseif event.kind == "Cleansed" then
			note(event.targetId, "Burn", "Broken")
			note(event.targetId, "Weakness", "Broken")
			note(event.targetId, "Delayed", "Broken")
			if event.freeze then
				note(event.targetId, "Freeze", "Broken")
			end
		elseif event.kind == "Reaction" and (event.reaction == "ThermalShatter" or event.reaction == "Overcharge") then
			note(event.targetId, "Burn", "Broken")
			note(event.targetId, "Freeze", "Broken")
		end
	end
	return notes
end

return StatusArt
