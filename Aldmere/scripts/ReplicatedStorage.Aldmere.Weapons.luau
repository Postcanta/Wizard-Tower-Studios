--!strict
-- Weapon, shield, armor, horse and barding definitions.
-- style: "1H" one-handed (shield allowed), "2H" two-handed, "Pole" two-handed polearm,
--        "Bow" (held in the left fist), "Crossbow", "Throw" (javelins, throwing axes, knives).
-- reach: studs from the body edge. swingTime: seconds from release to end of swing (ranged: the release).
-- damage: base damage for swings (Left/Right/Overhead) and thrusts.
-- ranged (Bow/Crossbow/Throw only): ammo per battle, launch speed (studs/s), damage and type, drawTime (seconds to
--   full draw; the crossbow's is the time to shoulder it), holdTime (bow: how long full draw stays steady), spread
--   (degrees, at full draw .. at the weakest release), gravity (studs/s^2), reloadTime (crossbow), releaseDelay
--   (seconds from release to the projectile leaving, matching the clip's Impact frame).

export type Weapon = {
	id: string,
	name: string,
	class: string,
	style: string,
	dirs: { string },
	reach: number,
	swingTime: number,
	swingDamage: number,
	thrustDamage: number,
	swingType: string,
	visual: { kind: string, length: number, color: Color3?, metal: Color3? },
	ranged: Ranged?,
	anim: string?, -- attack clip set instead of the style's: "Spear" (two-handed) / "SpearS" (with a shield): straight thrusts
	couchDamage: number?, -- lances: base damage of a couched-lance hit (scaled up by closing speed)
}

export type Ranged = {
	ammo: number,
	ammoName: string,
	speed: number,
	damage: number,
	damageType: string,
	drawTime: number,
	holdTime: number,
	spreadMin: number,
	spreadMax: number,
	gravity: number,
	reloadTime: number?,
	releaseDelay: number,
	spin: boolean?,
}

export type ArmorPiece = {
	id: string,
	name: string,
	slot: string, -- "head" | "body" | "legs"
	armor: number,
	weight: number,
	look: string, -- WeaponVisuals.BuildArmor shape
	color: Color3,
}

export type Shield = {
	id: string,
	name: string,
	size: Vector3,
	color: Color3,
	hp: number,
}

local ALL = { "Left", "Right", "Overhead", "Thrust" }
local SWINGS = { "Left", "Right", "Overhead" }
local SPEAR = { "Thrust", "Overhead" }

local AIM = { "Aim" }

local W: { [string]: Weapon } = {}

local function add(w: Weapon)
	W[w.id] = w
end

-- One-handed swords
add({ id = "ArmingSword", name = "Arming Sword", class = "Sword", style = "1H", dirs = ALL, reach = 3.4, swingTime = 0.3, swingDamage = 28, thrustDamage = 22, swingType = "Cut", visual = { kind = "Sword", length = 3 } })
add({ id = "Falchion", name = "Falchion", class = "Sword", style = "1H", dirs = SWINGS, reach = 3.2, swingTime = 0.28, swingDamage = 32, thrustDamage = 0, swingType = "Cut", visual = { kind = "Sword", length = 2.7 } })
add({ id = "Seax", name = "Long Seax", class = "Sword", style = "1H", dirs = ALL, reach = 2.8, swingTime = 0.24, swingDamage = 22, thrustDamage = 20, swingType = "Cut", visual = { kind = "Sword", length = 2.2 } })
-- One-handed axes and maces
add({ id = "HandAxe", name = "Hand Axe", class = "Axe", style = "1H", dirs = SWINGS, reach = 2.9, swingTime = 0.3, swingDamage = 34, thrustDamage = 0, swingType = "Cut", visual = { kind = "Axe", length = 2.6 } })
add({ id = "BeardedAxe", name = "Bearded Axe", class = "Axe", style = "1H", dirs = SWINGS, reach = 3.1, swingTime = 0.33, swingDamage = 38, thrustDamage = 0, swingType = "Cut", visual = { kind = "Axe", length = 2.9 } })
add({ id = "FlangedMace", name = "Flanged Mace", class = "Mace", style = "1H", dirs = SWINGS, reach = 2.8, swingTime = 0.32, swingDamage = 30, thrustDamage = 0, swingType = "Blunt", visual = { kind = "Mace", length = 2.6 } })
add({ id = "Club", name = "Studded Club", class = "Mace", style = "1H", dirs = SWINGS, reach = 2.7, swingTime = 0.3, swingDamage = 24, thrustDamage = 0, swingType = "Blunt", visual = { kind = "Mace", length = 2.5, color = Color3.fromRGB(105, 78, 52) } })
-- One-handed spear (usable with a shield)
add({ id = "ShortSpear", name = "Short Spear", class = "Spear", style = "1H", anim = "SpearS", dirs = SPEAR, reach = 5, swingTime = 0.3, swingDamage = 18, thrustDamage = 30, swingType = "Blunt", visual = { kind = "Spear", length = 5.5 } })
-- Two-handed swords, axes, maces
add({ id = "Greatsword", name = "Greatsword", class = "Sword", style = "2H", dirs = ALL, reach = 4.4, swingTime = 0.38, swingDamage = 44, thrustDamage = 32, swingType = "Cut", visual = { kind = "Greatsword", length = 4.4 } })
add({ id = "Bastard", name = "Bastard Sword", class = "Sword", style = "2H", dirs = ALL, reach = 3.9, swingTime = 0.34, swingDamage = 38, thrustDamage = 28, swingType = "Cut", visual = { kind = "Greatsword", length = 3.8 } })
add({ id = "Dane", name = "Long Axe", class = "Axe", style = "2H", dirs = SWINGS, reach = 4.3, swingTime = 0.42, swingDamage = 52, thrustDamage = 0, swingType = "Cut", visual = { kind = "Axe", length = 4.4 } })
add({ id = "Maul", name = "War Maul", class = "Mace", style = "2H", dirs = SWINGS, reach = 3.9, swingTime = 0.46, swingDamage = 50, thrustDamage = 0, swingType = "Blunt", visual = { kind = "Maul", length = 4 } })
-- Polearms
add({ id = "WarSpear", name = "War Spear", class = "Spear", style = "Pole", anim = "Spear", dirs = SPEAR, reach = 6, swingTime = 0.32, swingDamage = 20, thrustDamage = 38, swingType = "Blunt", visual = { kind = "Spear", length = 7 } })
add({ id = "Pike", name = "Pike", class = "Spear", style = "Pole", anim = "Spear", dirs = { "Thrust" }, reach = 8, swingTime = 0.36, swingDamage = 0, thrustDamage = 42, swingType = "Blunt", visual = { kind = "Spear", length = 9.5 } })
add({ id = "Glaive", name = "Glaive", class = "Polearm", style = "Pole", dirs = ALL, reach = 5.4, swingTime = 0.42, swingDamage = 46, thrustDamage = 30, swingType = "Cut", visual = { kind = "Glaive", length = 6.5 } })
add({ id = "Bill", name = "Billhook", class = "Polearm", style = "Pole", dirs = ALL, reach = 5.2, swingTime = 0.4, swingDamage = 42, thrustDamage = 32, swingType = "Cut", visual = { kind = "Glaive", length = 6.2 } })
-- Lance: a one-handed spear for horseback (works with a shield). Thrusts like a spear on foot; mounted at speed it
-- can be couched (CombatService.Couch).
add({ id = "Lance", name = "Lance", class = "Lance", style = "1H", anim = "SpearS", dirs = SPEAR, reach = 6.5, swingTime = 0.34, swingDamage = 14, thrustDamage = 30, swingType = "Blunt", visual = { kind = "Lance", length = 10 }, couchDamage = 70 })
-- Bows
add({ id = "HuntingBow", name = "Hunting Bow", class = "Bow", style = "Bow", dirs = AIM, reach = 0, swingTime = 0.55, swingDamage = 0, thrustDamage = 0, swingType = "Pierce", visual = { kind = "Bow", length = 3.4 },
	ranged = { ammo = 30, ammoName = "arrows", speed = 150, damage = 30, damageType = "Pierce", drawTime = 0.5, holdTime = 2.5, spreadMin = 0.6, spreadMax = 5, gravity = 40, releaseDelay = 0.08 } })
add({ id = "WarBow", name = "War Bow", class = "Bow", style = "Bow", dirs = AIM, reach = 0, swingTime = 0.6, swingDamage = 0, thrustDamage = 0, swingType = "Pierce", visual = { kind = "Bow", length = 4 },
	ranged = { ammo = 24, ammoName = "arrows", speed = 175, damage = 42, damageType = "Pierce", drawTime = 0.75, holdTime = 1.8, spreadMin = 0.5, spreadMax = 6, gravity = 36, releaseDelay = 0.09 } })
-- Crossbow
add({ id = "Crossbow", name = "Crossbow", class = "Crossbow", style = "Crossbow", dirs = AIM, reach = 0, swingTime = 0.25, swingDamage = 0, thrustDamage = 0, swingType = "Pierce", visual = { kind = "Crossbow", length = 2.6 },
	ranged = { ammo = 20, ammoName = "bolts", speed = 220, damage = 64, damageType = "Pierce", drawTime = 0.25, holdTime = 99, spreadMin = 0.3, spreadMax = 0.3, gravity = 30, reloadTime = 2.2, releaseDelay = 0.05 } })
-- Thrown (the weapon itself flies: it leaves the hand on release and the next one is drawn after)
add({ id = "Javelin", name = "Javelins", class = "Javelin", style = "Throw", dirs = AIM, reach = 0, swingTime = 0.32, swingDamage = 0, thrustDamage = 0, swingType = "Pierce", visual = { kind = "Javelin", length = 5 },
	ranged = { ammo = 3, ammoName = "javelins", speed = 110, damage = 58, damageType = "Pierce", drawTime = 0.45, holdTime = 99, spreadMin = 1, spreadMax = 6, gravity = 70, releaseDelay = 0.07 } })
add({ id = "ThrowingAxe", name = "Throwing Axes", class = "ThrowingAxe", style = "Throw", dirs = AIM, reach = 0, swingTime = 0.3, swingDamage = 0, thrustDamage = 0, swingType = "Cut", visual = { kind = "Axe", length = 1.9 },
	ranged = { ammo = 4, ammoName = "axes", speed = 90, damage = 42, damageType = "Cut", drawTime = 0.4, holdTime = 99, spreadMin = 1.2, spreadMax = 7, gravity = 75, releaseDelay = 0.07, spin = true } })
add({ id = "ThrowingKnife", name = "Throwing Knives", class = "ThrowingKnife", style = "Throw", dirs = AIM, reach = 0, swingTime = 0.26, swingDamage = 0, thrustDamage = 0, swingType = "Pierce", visual = { kind = "Sword", length = 1.1 },
	ranged = { ammo = 6, ammoName = "knives", speed = 120, damage = 24, damageType = "Pierce", drawTime = 0.3, holdTime = 99, spreadMin = 1, spreadMax = 6, gravity = 70, releaseDelay = 0.06, spin = true } })

local S: { [string]: Shield } = {
	RoundShield = { id = "RoundShield", name = "Round Shield", size = Vector3.new(2, 2, 0.22), color = Color3.fromRGB(132, 46, 40), hp = 300 },
	KiteShield = { id = "KiteShield", name = "Kite Shield", size = Vector3.new(1.6, 2.6, 0.22), color = Color3.fromRGB(40, 64, 120), hp = 380 },
	TowerShield = { id = "TowerShield", name = "Tower Shield", size = Vector3.new(1.9, 3.1, 0.26), color = Color3.fromRGB(70, 90, 50), hp = 520 },
}

-- Default 4-slot loadouts. Each slot: { weapon = id, shield = id? }
-- Armor. armor: rating against hits on that zone (see Config.ArmorFactor). weight slows the wearer (Config).
local A: { [string]: ArmorPiece } = {}
local function armor(p: ArmorPiece)
	A[p.id] = p
end
armor({ id = "Hood", name = "Wool Hood", slot = "head", armor = 4, weight = 0.3, look = "Hood", color = Color3.fromRGB(96, 74, 52) })
armor({ id = "Cap", name = "Padded Cap", slot = "head", armor = 12, weight = 0.6, look = "Cap", color = Color3.fromRGB(170, 150, 112) })
armor({ id = "NasalHelm", name = "Nasal Helm", slot = "head", armor = 28, weight = 1.5, look = "NasalHelm", color = Color3.fromRGB(150, 152, 158) })
armor({ id = "GreatHelm", name = "Barrel Helm", slot = "head", armor = 42, weight = 2.6, look = "GreatHelm", color = Color3.fromRGB(165, 168, 175) })
armor({ id = "Tunic", name = "Tunic", slot = "body", armor = 6, weight = 1, look = "Tunic", color = Color3.fromRGB(112, 86, 60) })
armor({ id = "Gambeson", name = "Gambeson", slot = "body", armor = 18, weight = 3, look = "Gambeson", color = Color3.fromRGB(184, 166, 128) })
armor({ id = "Mail", name = "Mail Hauberk", slot = "body", armor = 34, weight = 6, look = "Mail", color = Color3.fromRGB(128, 130, 136) })
armor({ id = "Plated", name = "Plated Mail", slot = "body", armor = 48, weight = 9, look = "Plated", color = Color3.fromRGB(176, 178, 186) })
armor({ id = "Wraps", name = "Leg Wraps", slot = "legs", armor = 4, weight = 0.4, look = "Wraps", color = Color3.fromRGB(110, 96, 80) })
armor({ id = "Boots", name = "Leather Boots", slot = "legs", armor = 10, weight = 1, look = "Boots", color = Color3.fromRGB(84, 58, 40) })
armor({ id = "Chausses", name = "Mail Chausses", slot = "legs", armor = 22, weight = 3, look = "Chausses", color = Color3.fromRGB(128, 130, 136) })

-- Horses. speed: top speed (studs/s); accel/decel: studs/s^2; turnSlow/turnFast: degrees per second at a standstill
-- and at top speed; hp: health; color: coat when solidCoat (otherwise the model's own bay coat), mane unused for now.
export type Horse = { id: string, name: string, speed: number, accel: number, decel: number, turnSlow: number, turnFast: number, hp: number, color: Color3, mane: Color3, solidCoat: boolean? }
local H: { [string]: Horse } = {
	Rouncey = { id = "Rouncey", name = "Rouncey", speed = 36, accel = 11, decel = 16, turnSlow = 150, turnFast = 80, hp = 140, color = Color3.fromRGB(150, 110, 70), mane = Color3.fromRGB(60, 42, 28) },
	Courser = { id = "Courser", name = "Courser", speed = 46, accel = 14, decel = 18, turnSlow = 160, turnFast = 75, hp = 160, color = Color3.fromRGB(120, 72, 40), mane = Color3.fromRGB(35, 26, 20) },
	Destrier = { id = "Destrier", name = "Destrier", speed = 41, accel = 10, decel = 15, turnSlow = 130, turnFast = 65, hp = 220, color = Color3.fromRGB(38, 33, 30), mane = Color3.fromRGB(20, 18, 16), solidCoat = true },
}

-- Horse armor. armor covers the whole horse (legs at half); weight slows it (Config.Horse.BardingSpeedPerWeight).
export type Barding = { id: string, name: string, armor: number, weight: number, look: string, color: Color3 }
local B: { [string]: Barding } = {
	None = { id = "None", name = "No barding", armor = 0, weight = 0, look = "None", color = Color3.new() },
	Caparison = { id = "Caparison", name = "Caparison", armor = 12, weight = 4, look = "Cloth", color = Color3.fromRGB(40, 64, 120) },
	MailBarding = { id = "MailBarding", name = "Mail Barding", armor = 30, weight = 12, look = "Mail", color = Color3.fromRGB(128, 130, 136) },
	PlatedBarding = { id = "PlatedBarding", name = "Plated Barding", armor = 45, weight = 20, look = "Plate", color = Color3.fromRGB(176, 178, 186) },
}

local ArmorSets = {
	None = {},
	Test = { head = "NasalHelm", body = "Mail", legs = "Chausses" },
	Levy = { head = "Hood", body = "Tunic", legs = "Wraps" },
	Archer = { head = "Cap", body = "Gambeson", legs = "Boots" },
	Soldier = { head = "NasalHelm", body = "Mail", legs = "Boots" },
	Knight = { head = "GreatHelm", body = "Plated", legs = "Chausses" },
}

-- Default loadouts. Each slot: { weapon = id, shield = id? }. Players get 4 slots in the real game; the Test kit has
-- 7 so every weapon style is on a key while stage 1 is being built.
local Loadouts = {
	Test = {
		{ weapon = "ArmingSword", shield = "RoundShield" },
		{ weapon = "Greatsword" },
		{ weapon = "WarSpear" },
		{ weapon = "WarBow" },
		{ weapon = "Crossbow" },
		{ weapon = "Javelin" },
		{ weapon = "Lance", shield = "KiteShield" },
	},
	SwordAndShield = { { weapon = "ArmingSword", shield = "RoundShield" } },
	TwoHander = { { weapon = "Dane" } },
	Spearman = { { weapon = "ShortSpear", shield = "TowerShield" } },
	Archer = { { weapon = "HuntingBow" }, { weapon = "Seax" } },
}

return {
	Weapons = W,
	Shields = S,
	Armor = A,
	ArmorSets = ArmorSets,
	Horses = H,
	Barding = B,
	Loadouts = Loadouts,
}
