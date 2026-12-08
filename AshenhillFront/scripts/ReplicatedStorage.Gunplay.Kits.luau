--[[
	Kits: Squad-style role loadouts per faction.
	Faction A (Ardent Coalition) = Ardent Arms + Halden Firearms
	Faction B (Imperial Compact) = Voss & Keller + Imperial Ordnance + IP Lauden
	The MG-26 and MG-38 are emplacements, not kit weapons.

	Weapon choice: each kit has Primaries / Secondaries lists picked on the deploy
	screen (Remotes.WeaponSelect). Primary / Secondary are the defaults and always
	come first. Kits.Extra adds options to every role of a faction.
	Kits.weapons(kit, choice) resolves a player's pick, falling back to the defaults.

	MagMult scales the weapon's SpareMags (rounded, at least 1).

	Role rules (Squad-style, per squad):
	  Category      = which list the role appears under in the deployment screen
	  Limit         = how many members of one squad may take it (nil = unlimited)
	  RequiresSquad = must be in a squad to pick it
	  LeaderOnly    = only the squad leader may pick it
]]

local Kits = {}

Kits.Categories = { "Command and Support Roles", "Squad Roles", "Fire Support Roles" }

-- Shared role definitions (faction tables below add the weapons)
Kits.Roles = {
	SquadLeader = { Name = "Squad Leader", Badge = "SL", Category = "Command and Support Roles", Limit = 1, LeaderOnly = true, RequiresSquad = true,
		Blurb = "Leads the squad. Carries a capable rifle and a sidearm." },
	Medic = { Name = "Medic", Badge = "MED", Category = "Command and Support Roles", Limit = 2, RequiresSquad = true, Medic = true,
		Blurb = "Revives incapacitated teammates. Lighter on ammunition." },
	Rifleman = { Name = "Rifleman", Badge = "RFL", Category = "Squad Roles",
		Blurb = "Standard infantry kit for general-purpose fighting. Always available." },
	Marksman = { Name = "Marksman", Badge = "MRK", Category = "Squad Roles", Limit = 1, RequiresSquad = true,
		Blurb = "Precise fire at long range. Make every round count." },
	AutoRifleman = { Name = "Automatic Rifleman", Badge = "AR", Category = "Fire Support Roles", Limit = 1, RequiresSquad = true,
		Blurb = "Sustained fire to pin the enemy down. Deploy the bipod for control." },
	Assault = { Name = "Assault", Badge = "AS", Category = "Fire Support Roles", Limit = 2, RequiresSquad = true,
		Blurb = "Close-quarters firepower for clearing buildings and trenches." },
}

Kits.Order = { "SquadLeader", "Medic", "Rifleman", "Marksman", "AutoRifleman", "Assault" }

-- Display names are per faction: the Ardent Coalition uses period English terms,
-- the Imperial Compact uses interwar Polish army terms. Id stays the same internally.
Kits.Faction = {
	A = {
		{ Id = "SquadLeader", Name = "Section Leader", Badge = "SEC", Primary = "R36A", Secondary = "P14", MagMult = 0.8 },
		{ Id = "Medic", Name = "Stretcher-Bearer", Badge = "SB", Primary = "R36", Secondary = "P14", MagMult = 0.7 },
		{ Id = "Rifleman", Name = "Rifleman", Badge = "RFL", Primary = "R36", Secondary = "P14" },
		{ Id = "Marksman", Name = "Sharpshooter", Badge = "SHP", Primary = "R17", Secondary = "P14" },
		{ Id = "AutoRifleman", Name = "Gunner", Badge = "GNR", Primary = "MG18", Secondary = "P14" },
		{ Id = "Assault", Name = "Bomber", Badge = "BMB", Primary = "R36A", Secondary = "P14" },
	},
	B = {
		{ Id = "SquadLeader", Name = "Dowódca Drużyny", Badge = "DD", Primary = "R29", Secondary = "P35", MagMult = 0.8, Primaries = { "FE1112C" } },
		{ Id = "Medic", Name = "Sanitariusz", Badge = "SAN", Primary = "R29", Secondary = "P27", MagMult = 0.7 },
		{ Id = "Rifleman", Name = "Strzelec", Badge = "STR", Primary = "R29", Secondary = "P27" },
		{ Id = "Marksman", Name = "Strzelec Wyborowy", Badge = "SW", Primary = "R29", Secondary = "P35", MagMult = 1.3 },
		{ Id = "AutoRifleman", Name = "Celowniczy RKM", Badge = "RKM", Primary = "VX40", Secondary = "P27" },
		{ Id = "Assault", Name = "Szturmowiec", Badge = "SZT", Primary = "VX40", Secondary = "P35", MagMult = 0.7, Primaries = { "FE1112C" } },
	},
}

-- options open to every role of a faction (added after the kit's own list)
Kits.Extra = {
	A = { Primaries = { "R11" }, Secondaries = {} }, -- R-11 Warden for every Ardent role (owner, 2026-12-02)
	B = { Primaries = {}, Secondaries = { "FE1112", "A220", "S110", "Volkspistole" } },
}

local function addUnique(list, id)
	if id and not table.find(list, id) then
		table.insert(list, id)
	end
end

-- copy role fields onto each faction kit so kit.Name / kit.Medic etc. work directly,
-- and build the weapon option lists (default first)
for faction, list in pairs(Kits.Faction) do
	local extra = Kits.Extra[faction] or {}
	for _, kit in ipairs(list) do
		for k, v in pairs(Kits.Roles[kit.Id]) do
			if kit[k] == nil then
				kit[k] = v
			end
		end
		local prim, sec = {}, {}
		addUnique(prim, kit.Primary)
		for _, id in ipairs(kit.Primaries or {}) do addUnique(prim, id) end
		for _, id in ipairs(extra.Primaries or {}) do addUnique(prim, id) end
		addUnique(sec, kit.Secondary)
		for _, id in ipairs(kit.Secondaries or {}) do addUnique(sec, id) end
		for _, id in ipairs(extra.Secondaries or {}) do addUnique(sec, id) end
		kit.Primaries, kit.Secondaries = prim, sec
	end
end

-- The kit's primary and sidearm for a player's choice { Primary = id?, Secondary = id? }.
function Kits.weapons(kit, choice): (string, string?)
	local p, s = kit.Primary, kit.Secondary
	if choice then
		if choice.Primary and table.find(kit.Primaries, choice.Primary) then
			p = choice.Primary
		end
		if choice.Secondary and table.find(kit.Secondaries, choice.Secondary) then
			s = choice.Secondary
		end
	end
	return p, s
end

function Kits.find(faction: string, kitId: string)
	local list = Kits.Faction[faction]
	if not list then
		return nil
	end
	for _, kit in ipairs(list) do
		if kit.Id == kitId then
			return kit
		end
	end
	return nil
end

return Kits
