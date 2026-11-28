--!strict
-- Troop types, test armies and battle tuning (stage 2: battle AI and formations).
-- class decides the formation a troop joins: Infantry -> I, Ranged -> II, Cavalry -> III.
-- loadout / armor use Weapons ids; horse + barding (cavalry) use Weapons.Horses / Weapons.Barding.
local Troops = {}

export type Troop = {
	id: string,
	name: string,
	class: string, -- "Infantry" | "Ranged" | "Cavalry"
	loadout: { any },
	armor: string, -- Weapons.ArmorSets key
	horse: string?,
	barding: string?,
	speed: number?,
}

Troops.Types = {
	Spearman = { id = "Spearman", name = "Levy Spearman", class = "Infantry", loadout = { { weapon = "ShortSpear", shield = "RoundShield" } }, armor = "Levy" },
	Footman = { id = "Footman", name = "Footman", class = "Infantry", loadout = { { weapon = "ArmingSword", shield = "KiteShield" } }, armor = "Soldier" },
	Axeman = { id = "Axeman", name = "Axeman", class = "Infantry", loadout = { { weapon = "Dane" } }, armor = "Levy" },
	Archer = { id = "Archer", name = "Archer", class = "Ranged", loadout = { { weapon = "HuntingBow" }, { weapon = "Seax" } }, armor = "Archer" },
	Crossbowman = { id = "Crossbowman", name = "Crossbowman", class = "Ranged", loadout = { { weapon = "Crossbow" }, { weapon = "Falchion" } }, armor = "Archer" },
	Lancer = { id = "Lancer", name = "Lancer", class = "Cavalry", loadout = { { weapon = "Lance", shield = "KiteShield" }, { weapon = "ArmingSword", shield = "KiteShield" } }, armor = "Soldier", horse = "Courser", barding = "Caparison" },
} :: { [string]: Troop }

-- Test armies: troop type -> count. "Small" for quick checks, "Large" for the ~200-soldier performance target.
Troops.Armies = {
	Small = { Footman = 6, Spearman = 6, Archer = 6, Lancer = 3 },
	Medium = { Footman = 14, Spearman = 12, Axeman = 4, Archer = 10, Crossbowman = 4, Lancer = 6 },
	Large = { Footman = 30, Spearman = 26, Axeman = 8, Archer = 20, Crossbowman = 8, Lancer = 8 },
}

-- Formation numbers by class
Troops.FormationOf = { Infantry = 1, Ranged = 2, Cavalry = 3 }
Troops.FormationNames = { "Infantry", "Archers", "Cavalry" }


-- Arrangements a formation can take (the player's Ctrl+F5 menu; the enemy commander uses them too). Each changes the
-- slot layout (BattleService.slotLocal); ShieldWall also makes shield-bearers raise their shields and hold the line.
Troops.Arrangements = {
	{ id = "Line", name = "Line", hint = "ranks across the front" },
	{ id = "ShieldWall", name = "Shield Wall", hint = "packed tight, shields up, holds its ground" },
	{ id = "Loose", name = "Loose", hint = "spread out: fewer arrows find a mark" },
	{ id = "Circle", name = "Circle", hint = "rings facing outward" },
	{ id = "Square", name = "Square", hint = "a hollow square facing outward" },
	{ id = "Column", name = "Column", hint = "narrow and deep, for marching" },
	{ id = "Wedge", name = "Wedge", hint = "a point to drive into the enemy" },
}
Troops.ArrangementIndex = {}
for i, a in Troops.Arrangements do
	Troops.ArrangementIndex[a.id] = i
end

-- Side A is the player's.
Troops.Sides = {
	A = { name = "Your army", color = Color3.fromRGB(46, 84, 150) },
	B = { name = "Enemy army", color = Color3.fromRGB(150, 44, 40) },
}

-- Formation shapes: soldiers per rank, spacing across and between ranks (studs).
Troops.Shapes = {
	[1] = { perRank = 12, across = 3.2, between = 3.6 },
	[2] = { perRank = 10, across = 4, between = 4 },
	[3] = { perRank = 6, across = 7, between = 10 },
}

Troops.Battle = {
	FieldCenter = Vector3.new(0, 0, 330), -- open ground south of the yard
	Separation = 120, -- studs between the two armies' front lines at the start
	Gap = 14, -- studs between formations side by side / archers behind infantry
	Tick = 0.25, -- seconds between a soldier's decisions (staggered)
	EngageHold = 10, -- holding melee soldiers fight enemies this close
	ChargeEngage = 400, -- charging soldiers look this far for a target
	MaxOnTarget = 3, -- melee soldiers piling onto one enemy
	BowRange = 70,
	CleanupDelay = 12, -- seconds after the end before the field is cleared
	EnemyChargeDistance = 40, -- the enemy commander charges when its infantry is this close
}

return Troops
