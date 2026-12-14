--!strict
-- P10k: what the school selection screen says about a school, worked out from the spells so it stays true as they
-- change. Owner: U. Pure data: ratings by role, the spells to show as cards, and the school's unlock list.

local ProgressionConfig = require("./ProgressionConfig")
local SchoolConfig = require("../Spells/SchoolConfig")
local SpellConfig = require("../Spells/SpellConfig")

export type Role = "Damage" | "Defense" | "Support" | "Control"
export type Ratings = { [Role]: number } -- 0 to 5
export type UnlockRow = { spellId: string, name: string, cost: number, level: number, others: number }

local SchoolProfile = {}

SchoolProfile.Roles = table.freeze({ "Damage", "Defense", "Support", "Control" } :: { Role })
SchoolProfile.MaxRating = 5

-- What each effect does for its side. Charm (the next hit deals more) counts as damage: an offensive buff. Haste,
-- Delay and Deflect change who acts and where attacks land: control.
SchoolProfile.RoleOf = table.freeze({
	Damage = "Damage",
	Burn = "Damage",
	Charm = "Damage",
	Shield = "Defense",
	Reflect = "Defense",
	Evade = "Defense",
	Taunt = "Defense",
	Focus = "Defense", -- P14
	Heal = "Support",
	Regen = "Support",
	Revive = "Support",
	Energy = "Support",
	Cleanse = "Support",
	Bond = "Support",
	Freeze = "Control",
	Weaken = "Control",
	Dispel = "Control",
	Trap = "Control",
	Interrupt = "Control",
	Delay = "Control",
	Haste = "Control",
	Deflect = "Control",
} :: { [string]: Role })

-- How many of a school's own spells do each role (a spell counts once per role).
function SchoolProfile.counts(school: string): { [Role]: number }
	local counts: { [Role]: number } = { Damage = 0, Defense = 0, Support = 0, Control = 0 }
	for _, spell in SpellConfig.All do
		if spell.school == school then
			local seen: { [Role]: boolean } = {}
			for _, effect in spell.effects do
				local role = SchoolProfile.RoleOf[effect.kind]
				if role and not seen[role] then
					seen[role] = true
					counts[role] += 1
				end
			end
		end
	end
	return counts
end

-- Ratings against the other schools: the school with the most spells in a role rates 5 there. A role a school has
-- any spell for rates at least 1; none, 0.
function SchoolProfile.ratings(school: string): Ratings
	local most: { [Role]: number } = { Damage = 0, Defense = 0, Support = 0, Control = 0 }
	for _, id in SchoolConfig.Ids do
		for role, n in SchoolProfile.counts(id) do
			most[role] = math.max(most[role], n)
		end
	end
	local own = SchoolProfile.counts(school)
	local ratings: Ratings = {}
	for _, role in SchoolProfile.Roles do
		local n = own[role]
		ratings[role] = if n == 0 or most[role] == 0
			then 0
			else math.max(1, math.floor(SchoolProfile.MaxRating * n / most[role] + 0.5))
	end
	return ratings
end

-- Three of the school's spells to show: its showcase, else its first three by unlock level.
function SchoolProfile.showcase(school: string): { string }
	local entry = SchoolConfig.ById[school]
	if entry and #entry.showcase > 0 then
		return table.clone(entry.showcase)
	end
	local rows = SchoolProfile.unlockRows(school)
	local ids = {}
	for i = 1, math.min(3, #rows) do
		table.insert(ids, rows[i].spellId)
	end
	return ids
end

-- The school's own spells with the level its wizards learn each (and everyone else's), soonest first.
function SchoolProfile.unlockRows(school: string): { UnlockRow }
	local rows: { UnlockRow } = {}
	for _, spell in SpellConfig.All do
		local unlock = ProgressionConfig.Unlocks[spell.id]
		if spell.school == school and unlock then
			table.insert(rows, {
				spellId = spell.id,
				name = spell.displayName,
				cost = spell.cost,
				level = unlock.own,
				others = unlock.other,
			})
		end
	end
	table.sort(rows, function(a, b)
		return if a.level == b.level then a.name < b.name else a.level < b.level
	end)
	return rows
end

return table.freeze(SchoolProfile)
