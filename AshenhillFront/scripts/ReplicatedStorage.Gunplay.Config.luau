--[[
	Gunplay Config: global tuning for the Squad-lite gunplay system.
	Units: studs unless noted. The armory is authored at 1 stud = 0.28 m.
]]

local Config = {}

Config.STUD_M = 0.28
Config.BulletGravity = 9.81 / Config.STUD_M -- real gravity for bullets (studs/s^2); workspace.Gravity is for characters
Config.BulletStep = 1 / 60 -- fixed simulation step shared by client and server
Config.MaxBulletLife = 4 -- seconds
Config.MaxBulletDistance = 1100 / Config.STUD_M -- ~1.1 km

Config.FriendlyFire = true -- Squad has friendly fire on
Config.HitMarkers = false -- Squad has no hitmarkers; set true for arcade feedback
Config.HipFireDot = true -- Squad-lite: faint dot where the barrel points
Config.ExactAmmoCount = false -- false = magazine shown as an estimate (Squad style)
Config.DebugShots = false -- print how each shot was shared (full / report / nothing)
Config.DebugHits = false -- print every server hit check (accept / reject, how far off, rewind age)

-- Testing: in Studio playtests every role is open (no squad, leader or limit checks).
-- Live servers always enforce the role rules. Set false to test the real rules in Studio.
Config.UnlockAllRolesInStudio = true
function Config.rolesUnlocked(): boolean
	return Config.UnlockAllRolesInStudio and game:GetService("RunService"):IsStudio()
end

Config.Movement = {
	Walk = 14,
	Sprint = 20,
	Crouch = 8,
	Prone = 3,
	Aim = 8,
	CrouchCameraDrop = 1.6,
	CrouchHipHeightDrop = 1.1,
}

Config.Stamina = {
	Max = 100,
	SprintDrain = 9, -- per second
	Regen = 14, -- per second
	RegenDelay = 1.2,
	MinToSprint = 10,
	JumpCost = 15,
	HoldBreathDrain = 18,
	HoldBreathMax = 5, -- seconds of steady aim
}

Config.Health = {
	Max = 100,
	BleedOutTime = 60,
	ReviveTime = 5,
	ReviveRange = 7,
	ReviveHealth = 35,
	ReviveRequiresMedic = true,
	HeadshotSkipsDowned = true, -- head hits that would down you kill outright
	OverkillDamage = 140, -- single hits this big kill outright
	RespawnDelay = 5,
}

-- Damage multipliers by R15 body part
Config.HitZones = {
	Head = 4.0,
	UpperTorso = 1.0,
	LowerTorso = 0.9,
	HumanoidRootPart = 0.9,
	LeftUpperArm = 0.6, RightUpperArm = 0.6,
	LeftLowerArm = 0.5, RightLowerArm = 0.5,
	LeftHand = 0.4, RightHand = 0.4,
	LeftUpperLeg = 0.65, RightUpperLeg = 0.65,
	LeftLowerLeg = 0.55, RightLowerLeg = 0.55,
	LeftFoot = 0.45, RightFoot = 0.45,
}

Config.Camera = {
	FOV = 80,
	ADSZoom = 1.25, -- Squad-lite iron sight magnification
	PistolADSZoom = 1.1,
	HoldBreathZoom = 1.12, -- extra zoom while holding breath
}

Config.Sway = {
	-- base sway in degrees while aiming, standing still, full stamina
	ADSBase = 0.18,
	HipBase = 0.6,
	MovingMult = 3.0,
	CrouchMult = 0.65,
	ProneMult = 0.4,
	LowStaminaMult = 2.2,
	HoldBreathMult = 0.25,
	BipodMult = 0.08,
	SuppressedMult = 2.5,
}

-- Weapon handling feel (milsim: Squad / Tarkov / Arma / Ready or Not).
-- Time multipliers are applied to every gun in Weapons at load, so the server's
-- reload / draw timing stays in step with the client animations.
-- Spring values: Freq in Hz (lower = heavier, slower to settle), Damp 0..1 (higher = less bounce).
-- Heavier guns (Weight > 1) get proportionally lower spring frequencies.
Config.Handling = {
	ADSTimeMult = 1.45, -- raising the gun to the eye
	DrawTimeMult = 1.35,
	ReloadTimeMult = 1.12,
	CycleTimeMult = 1.12, -- bolt / hammer cycling

	SprintIn = 2.6, -- sprint pose blend speed (per second); lower = slower to lower the gun
	SprintOut = 2.8, -- speed coming back up out of sprint (you can't fire until mostly up)
	AimSettle = 10, -- extra smoothing on the ADS blend; lower = floatier
	FovRate = 7,

	ViewmodelPos = { Freq = 5.5, Damp = 0.62 }, -- recoil push-back of the gun
	ViewmodelRot = { Freq = 5, Damp = 0.6 }, -- recoil muzzle climb / roll of the gun
	CameraKick = { Freq = 3.4, Damp = 0.88 }, -- recovering part of the camera recoil
	Inertia = { Freq = 3.2, Damp = 0.78 }, -- gun lagging behind mouse turns
	InertiaLag = 0.035, -- seconds of turn the gun lags by at hip (x Weight)
	InertiaADSMult = 0.35, -- aimed: the gun is tucked in, less lag
	InertiaMax = { Pitch = 0.1, Yaw = 0.14 }, -- radians
	MoveLag = { Freq = 2.6, Damp = 0.8 }, -- gun drifting against strafe / forward movement
	MoveLagAmount = 0.006, -- studs of offset per stud/s of movement

	BobWalkRate = 6.2, -- radians per second of the step cycle
	BobSprintRate = 9,
	BobAmount = 0.04,
	BobBlend = 5, -- how fast bob fades in / out when you start / stop
	BreathRate = 1.6, -- radians per second (about one breath every 4 s)
	BreathAmount = 0.012, -- studs, hip; aimed is a third of this

	-- head bob on the camera itself (shares the step cycle with the gun bob).
	-- Height in studs, Pitch / Roll in radians (0.0017 rad = 0.1 deg).
	CamBobWalk = { Height = 0.025, Pitch = 0.0012, Roll = 0.0017 },
	CamBobSprint = { Height = 0.06, Pitch = 0.003, Roll = 0.0045 },
	CamBobFullSpeed = 12, -- studs/s at which the bob reaches full strength
	CamBobADSMult = 0.35, -- aimed: steadier view
}

-- Body inertia (Tarkov-style): the character has momentum. Speed builds and bleeds
-- off over time, sharp direction changes cost speed, there's almost no air control,
-- and landing from a jump slows you. Heavier weapons (Weight) and low stamina make
-- it all more sluggish. Works on top of Config.Movement's per-stance speeds.
Config.Inertia = {
	-- Needs StarterPlayer.DevComputerMovementMode / DevTouchMovementMode = Scriptable
	-- (Movement drives the Humanoid itself). If you set this false, put both back to
	-- UserChoice so Roblox's own controls move the character again.
	Enabled = true,
	Accel = 30, -- studs/s^2 speeding up (walk 14 reached in ~0.5 s)
	Decel = 38, -- studs/s^2 slowing down / stopping
	SprintAccel = 18, -- building up from walk to sprint is slower
	AirAccel = 4, -- steering in the air
	WeightExponent = 0.6, -- accel is divided by Weight ^ this
	LowStaminaMult = 0.75, -- accel multiplier at zero stamina
	LandingKeep = 0.55, -- fraction of speed kept when you land from a jump
	LandingDip = 0.12, -- studs the gun dips when you land

	LeanFreq = 0.8, -- Hz; lower = slower, heavier lean (critically damped, no overshoot). 0.8 = ~0.8 s to settle
	LeanGunRoll = 0.05, -- gun rolls against the lean motion while it's moving (radians per unit/s)
	LeanGunShift = 0.025, -- studs the gun trails sideways while leaning in / out
}

Config.Suppression = {
	Radius = 9, -- studs from the camera a bullet must pass
	PerNearMiss = 0.3,
	Decay = 0.35, -- per second
}

Config.SpeedOfSound = 343 / Config.STUD_M

Config.Factions = {
	A = {
		Name = "Ardent Coalition",
		Short = "ARD",
		TeamColor = BrickColor.new("Steel blue"),
		Sleeve = Color3.fromRGB(116, 104, 74),
		Cuff = Color3.fromRGB(92, 82, 58),
		Glove = Color3.fromRGB(70, 52, 36),
		Torso = Color3.fromRGB(116, 104, 74),
	},
	B = {
		Name = "Imperial Compact",
		Short = "IMP",
		TeamColor = BrickColor.new("Crimson"),
		Sleeve = Color3.fromRGB(84, 90, 84),
		Cuff = Color3.fromRGB(64, 69, 64),
		Glove = Color3.fromRGB(46, 40, 34),
		Torso = Color3.fromRGB(84, 90, 84),
	},
}

return Config
