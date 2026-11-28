--!strict
-- Aldmere combat tuning. Faster-paced than the genre norm (see DECISIONS.md).
local Config = {}

Config.Directions = { "Left", "Right", "Overhead", "Thrust" }

-- A block must be held toward the side the attack comes FROM on the defender's screen.
-- An attacker's Left swing (wound up on their left) arrives on the defender's right.
Config.BlockFor = {
	Left = "Right",
	Right = "Left",
	Overhead = "Overhead",
	Thrust = "Thrust",
}

-- Timings (seconds)
Config.MinWindup = 0.22 -- shortest possible ready before a swing leaves
Config.FullChargeTime = 0.45 -- holding this long gives full damage
Config.ChargeMinMult = 0.75 -- damage multiplier for a quick (minimum) windup
Config.RecoverTime = 0.28 -- after a swing finishes
Config.RecoilTime = 0.38 -- attacker after being blocked
Config.ParryWindow = 0.2 -- block raised this close before impact = parry
Config.ParryStunTime = 0.7 -- attacker after being parried
Config.StaggerTime = 0.32 -- defender interrupted by a hit

-- Hit geometry
Config.BodyRadius = 1.3
Config.HalfArc = {
	Left = math.rad(75),
	Right = math.rad(75),
	Overhead = math.rad(35),
	Thrust = math.rad(25),
}
Config.HitChecks = { 0.35, 0.55, 0.75 } -- fractions of the swing at which the server tests for hits
Config.BlockFacingDot = 0.3 -- defender must face the attacker at least this much to block
Config.FriendlyFire = true -- always on (DECISIONS.md)

-- Movement
Config.WalkSpeed = 16
Config.ReadySpeedMult = 0.8
Config.BlockSpeedMult = 0.7
Config.StunSpeedMult = 0.45
Config.KickSpeedMult = 0.4

-- Input
Config.DirectionSampleTime = 0.14 -- mouse movement in this window picks the direction
Config.DirectionDeadzone = 3 -- pixels; below this the last direction is reused

-- Kick (E / gamepad B): breaks a block or a wind-up. Ignores armor; does little damage.
Config.Kick = {
	time = 0.5, -- the whole kick
	hitAt = 0.18, -- when the foot lands
	reach = 2.8, -- studs from the body edge
	halfArc = math.rad(45),
	stagger = 0.75, -- how long the target is knocked off balance
	damage = 5,
	cooldown = 1.2,
}

-- Armor: damage * 100 / (100 + armor * factor). Blunt goes through armor best, cuts worst.
Config.ArmorFactor = { Cut = 2.2, Pierce = 1.4, Blunt = 0.9 }
Config.ArmorSpeedPerWeight = 0.006 -- walk speed lost per point of worn armor weight
-- Where a hit lands. Melee: overheads land on the head, everything else on the body.
Config.MeleeZone = { Left = "body", Right = "body", Overhead = "head", Thrust = "body" }
Config.ZoneMult = { head = 1.25, body = 1, arms = 0.7, legs = 0.75 }
Config.ProjectileHeadMult = 1.4 -- projectiles to the head (on top of ZoneMult)

-- Shields: damage blocked is taken off the shield's hp; axes chew through them.
Config.ShieldDamageMult = { Axe = 1.6, ThrowingAxe = 1.6, Javelin = 1.2 }

-- Ranged
Config.AimSpeedMult = 0.55 -- walk speed while drawing / aiming
Config.ReloadSpeedMult = 0.6
Config.MinDraw = 0.3 -- releasing a bow or throw earlier than this fraction of drawTime cancels it
Config.MoveSpread = 2.5 -- degrees of extra spread when moving at full walk speed
Config.OverHoldSpread = 2 -- degrees per second once a bow has been held past its holdTime
Config.ProjectileLife = 5 -- seconds before a miss is cleaned up
Config.AimFov = 52 -- camera field of view while aiming a bow or crossbow
Config.StuckLifetime = 12 -- seconds a stuck arrow/javelin stays in the world

-- Spread cone (degrees) and draw fraction (0..1) for a ranged weapon held `held` seconds while moving at
-- `moveSpeed`. Shared so the client's crosshair matches what the server fires.
function Config.Spread(r: any, style: string, held: number, moveSpeed: number): (number, number)
	local draw = math.clamp(held / r.drawTime, 0, 1)
	local spread = r.spreadMax + (r.spreadMin - r.spreadMax) * draw
	if style == "Bow" then
		local over = held - r.drawTime - r.holdTime
		if over > 0 then
			spread = math.min(r.spreadMax, spread + over * Config.OverHoldSpread)
		end
	end
	spread += Config.MoveSpread * math.clamp(moveSpeed / Config.WalkSpeed, 0, 1)
	return spread, draw
end

-- Horses (MountService, HorseMotor, HorseClient)
Config.Horse = {
	ReverseSpeed = 6, -- studs/s backing up
	CoastDecel = 0.35, -- fraction of decel when no throttle is held
	BardingSpeedPerWeight = 0.008, -- top speed lost per point of barding weight
	MountRange = 9, -- studs from the horse to take the prompt
	RespawnTime = 15,
	AimSendInterval = 0.1, -- the rider's look direction is sent this often
	MaxAimYaw = math.rad(110), -- how far the rider's upper body turns off the horse's heading
	-- couched lance
	CouchMinSpeed = 22, -- studs/s needed to couch; it lifts below 75% of this
	CouchLaneHalfWidth = 4, -- a couched lance hits what is within this many studs either side of the horse's line
	CouchCooldown = 1.5,
	CouchSpeedDiv = 40, -- damage x (1 + closing speed / this)
	-- rearing: a frontal spear/pike thrust into a moving horse (or its rider) stops the charge
	RearMinSpeed = 12,
	RearTime = 1.4,
	RiderStaggerOnRear = 1.0,
	-- jumping (Space / gamepad A / the touch jump button while mounted; F dismounts)
	JumpPower = 42, -- about 4.5 studs high
	JumpCooldown = 1.0,
	-- trampling: a horse moving at least this fast knocks down infantry in front of it and loses some momentum
	TrampleMinSpeed = 14,
	TrampleDamagePerSpeed = 0.9, -- blunt damage per stud/s of horse speed
	TrampleStagger = 1.2, -- seconds knocked off their feet
	TrampleSlow = 0.65, -- the horse keeps this fraction of its speed after each bump
	TrampleReach = 4.2, -- studs ahead of the horse's centre
	TrampleHalfWidth = 2.2,
}

-- Picking up arrows, bolts and thrown weapons stuck in the ground (G / gamepad LB / tap)
Config.PickupRange = 7

Config.NpcRespawnTime = 5

return Config
