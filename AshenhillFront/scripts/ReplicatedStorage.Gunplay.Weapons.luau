--[[
	Weapons: per-gun stats. Models live in ReplicatedStorage.Gunplay.WeaponModels.<Id>
	(rigged from the Armory 1910-1940 imports; Handle = trigger origin, -Z = muzzle).

	Part animation data comes from the gun-db (db/<maker>/<model>/*.json, x-game.animation).
	Directions/axes below are written in gun-db space (x = toward muzzle, y = shooter's left,
	z = up) and converted with Weapons.dbToHandle().

	Interval   = minimum seconds between shots (server enforces this)
	Recoil     = Pitch/Yaw in degrees of camera kick per shot, Kick = studs the gun is pushed back
	Spread     = ADS in MOA (mechanical accuracy), Hip in degrees
]]

local Config = require(script.Parent.Config)

local Weapons = {}

function Weapons.dbToHandle(v: Vector3): Vector3
	return Vector3.new(-v.Y, v.Z, -v.X)
end

local function mag(dir, dist)
	return { part = "mag", dir = dir, dist = dist }
end

local DOWN = Vector3.new(0, 0, -1)
local LEFT = Vector3.new(0, 1, 0)
local RIGHT = Vector3.new(0, -1, 0)
local function pistolMagDir(deg)
	local r = math.rad(deg)
	return Vector3.new(-math.sin(r), 0, -math.cos(r))
end

Weapons.List = {
	R17 = {
		Name = "R-17 Valiant", Maker = "Ardent Arms", Class = "Rifle", Caliber = "7.7x56",
		Action = "Bolt", Modes = { "Bolt" }, Interval = 1.05, CycleTime = 0.85,
		MagSize = 10, ChamberPlusOne = true, SpareMags = 6, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 2.9, Empty = 3.5 },
		Recoil = { Pitch = 3.4, Yaw = 0.8, Kick = 0.34, Roll = 4, Recover = 0.55, BipodMult = 0.45 },
		Spread = { ADS = 1.5, Hip = 3.0 },
		ADSTime = 0.32, Draw = 0.7, Weight = 1.05, ZeroM = 100,
		Sound = "Rifle",
		Anim = {
			Bolt = { part = "bolt", travel = 0.35 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(DOWN, 1.1),
			-- modelled folded back; gun-db fold -90 swings the legs down
			Bipod = { legs = { bipod_leg_L = { fold = -90, splay = 12 }, bipod_leg_R = { fold = -90, splay = -12 } }, deployedByDefault = false },
		},
	},
	R29 = {
		Name = "R-29 Halberd", Maker = "Voss & Keller", Class = "Rifle", Caliber = "7.5x55",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.15,
		MagSize = 10, ChamberPlusOne = true, SpareMags = 7, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 2.6, Empty = 3.2 },
		Recoil = { Pitch = 2.5, Yaw = 0.7, Kick = 0.28, Roll = 3, Recover = 0.6, BipodMult = 0.45 },
		Spread = { ADS = 2.0, Hip = 3.0 },
		ADSTime = 0.3, Draw = 0.65, Weight = 1.0, ZeroM = 100,
		Sound = "Rifle",
		Anim = {
			Bolt = { part = "bolt", travel = 0.3 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(DOWN, 1.1),
			Bipod = { legs = { bipod_leg_L = { fold = -90, splay = 12 }, bipod_leg_R = { fold = -90, splay = -12 } }, deployedByDefault = false },
		},
	},
	R36 = {
		Name = "R-36 Peregrine", Maker = "Ardent Arms", Class = "Carbine", Caliber = "8x33",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.11, Suppressed = true,
		MagSize = 20, ChamberPlusOne = true, SpareMags = 6, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 2.4, Empty = 2.9 },
		Recoil = { Pitch = 1.5, Yaw = 0.5, Kick = 0.2, Roll = 2, Recover = 0.65 },
		Spread = { ADS = 3.0, Hip = 2.6 },
		ADSTime = 0.26, Draw = 0.55, Weight = 0.9, ZeroM = 100,
		Sound = "Suppressed",
		Anim = {
			Bolt = { part = "bolt", travel = 0.3 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(DOWN, 0.9),
		},
	},
	R36A = {
		Name = "R-36A Peregrine", Maker = "Ardent Arms", Class = "Carbine", Caliber = "8x33",
		Action = "Select", Modes = { "Semi", "Auto" }, Interval = 0.1, Suppressed = true,
		MagSize = 30, ChamberPlusOne = true, SpareMags = 5, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 2.5, Empty = 3.0 },
		Recoil = { Pitch = 1.35, Yaw = 0.45, Kick = 0.18, Roll = 2, Recover = 0.6, AutoMult = 0.85 },
		Spread = { ADS = 3.5, Hip = 2.4 },
		ADSTime = 0.27, Draw = 0.55, Weight = 0.92, ZeroM = 100,
		Sound = "Suppressed",
		Anim = {
			Bolt = { part = "bolt", travel = 0.3 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(DOWN, 1.3),
			Selector = { part = "fire_selector", deg = { Safe = 0, Semi = 45, Auto = 90 } },
		},
	},
	P14 = {
		Name = "P-14 Sentinel", Maker = "Halden Firearms", Class = "Pistol", Caliber = "9mm",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.11,
		MagSize = 17, ChamberPlusOne = true, SpareMags = 3, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 1.7, Empty = 2.1 },
		Recoil = { Pitch = 2.4, Yaw = 0.9, Kick = 0.12, Roll = 3, Recover = 0.7 },
		Spread = { ADS = 6.0, Hip = 2.2 },
		ADSTime = 0.2, Draw = 0.4, Weight = 0.7, ZeroM = 25,
		Sound = "Pistol",
		Anim = {
			Slide = { part = "slide", travel = 0.15 },
			Hammer = { part = "hammer", deg = -55 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(pistolMagDir(15), 1.0),
		},
	},
	P27 = {
		Name = "P-27 Chancellor", Maker = "Imperial Ordnance", Class = "Pistol", Caliber = "7.65mm",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.12,
		MagSize = 8, ChamberPlusOne = true, SpareMags = 4, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 1.6, Empty = 2.0 },
		Recoil = { Pitch = 2.0, Yaw = 0.8, Kick = 0.1, Roll = 3, Recover = 0.7 },
		Spread = { ADS = 7.0, Hip = 2.3 },
		ADSTime = 0.18, Draw = 0.35, Weight = 0.65, ZeroM = 25,
		Sound = "Pistol",
		Anim = {
			Slide = { part = "slide", travel = 0.11 },
			Hammer = { part = "hammer", deg = -50 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(pistolMagDir(12), 0.9),
		},
	},
	P35 = {
		Name = "P-35 Bastion", Maker = "Voss & Keller", Class = "Pistol", Caliber = "7x46",
		Action = "Revolver", Modes = { "Single Action" }, Interval = 0.5, CycleTime = 0.38,
		MagSize = 6, ChamberPlusOne = false, SpareRounds = 30, OpenBolt = false,
		Reload = { Style = "Revolver", Open = 0.55, PerRound = 0.55, Close = 0.45 },
		Recoil = { Pitch = 4.5, Yaw = 1.2, Kick = 0.16, Roll = 5, Recover = 0.65 },
		Spread = { ADS = 5.0, Hip = 2.6 },
		ADSTime = 0.22, Draw = 0.45, Weight = 0.75, ZeroM = 25,
		Sound = "Revolver",
		Anim = {
			Hammer = { part = "hammer", deg = -45 },
			Trigger = { part = "trigger", deg = 14 },
			Gate = { part = "loading_gate", deg = 80, axis = "Z" },
			Ejector = { part = "ejector_lever", deg = 55 },
		},
	},
	MG18 = {
		Name = "MG-18 Rook", Maker = "Ardent Arms", Class = "LMG", Caliber = "7.7x56",
		Action = "Auto", Modes = { "Auto" }, Interval = 60 / 550,
		MagSize = 50, ChamberPlusOne = false, SpareMags = 4, OpenBolt = true,
		Reload = { Style = "Belt", Tactical = 5.6, Empty = 5.6 },
		Recoil = { Pitch = 1.6, Yaw = 0.8, Kick = 0.22, Roll = 2, Recover = 0.5, BipodMult = 0.25 },
		Spread = { ADS = 4.0, Hip = 4.5 },
		ADSTime = 0.45, Draw = 1.0, Weight = 1.5, ZeroM = 200, SpeedMult = 0.88,
		Sound = "MG",
		Anim = {
			Bolt = { part = "bolt", travel = 0.57, openBolt = true },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(LEFT, 1.0),
			Cover = { part = "feed_cover", deg = 80 }, -- positive = hinges up (gun-db lists -80, which swings down in this rig)
			Bipod = { legs = { bipod_leg_L = { fold = -70, splay = 12 }, bipod_leg_R = { fold = -70, splay = -12 } }, deployedByDefault = true },
		},
	},
	VX40 = {
		Name = "VX-40 Tempest", Maker = "Voss & Keller", Class = "LMG", Caliber = "7.5x55",
		Action = "Select", Modes = { "Semi", "Auto" }, Interval = 60 / 500,
		MagSize = 20, ChamberPlusOne = false, SpareMags = 9, OpenBolt = true,
		Reload = { Style = "Mag", Tactical = 3.0, Empty = 3.6 },
		Recoil = { Pitch = 1.9, Yaw = 0.8, Kick = 0.24, Roll = 2, Recover = 0.55, AutoMult = 0.9, BipodMult = 0.3 },
		Spread = { ADS = 3.0, Hip = 4.0 },
		ADSTime = 0.4, Draw = 0.9, Weight = 1.35, ZeroM = 200, SpeedMult = 0.92,
		Sound = "Rifle",
		Anim = {
			Bolt = { part = "bolt", travel = 0.54 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(LEFT, 1.1),
			Bipod = { legs = { bipod_leg_L = { fold = -80, splay = 0 }, bipod_leg_R = { fold = -80, splay = 0 } }, deployedByDefault = true },
		},
	},
	MG26 = {
		Name = "MG-26 Ironclad", Maker = "Imperial Ordnance", Class = "HMG", Caliber = "7.7x58",
		Action = "Auto", Modes = { "Auto" }, Interval = 60 / 480, Emplacement = true,
		MagSize = 250, ChamberPlusOne = false, SpareMags = math.huge, OpenBolt = false,
		Reload = { Style = "Belt", Tactical = 7.0, Empty = 7.0 },
		Recoil = { Pitch = 0.35, Yaw = 0.25, Kick = 0.08, Roll = 0, Recover = 0.85 },
		Spread = { ADS = 4.0, Hip = 4.0 },
		ADSTime = 0, Draw = 0, Weight = 1, ZeroM = 300,
		Sound = "HMG",
		Traverse = 70, Elevation = { -15, 20 },
		Anim = {
			Trigger = { part = "trigger", deg = 14 },
			BoltRot = { part = "bolt", deg = 75 },
			Cover = { part = "feed_cover", deg = 80 },
		},
	},
	MG38 = {
		Name = "MG-38 Titan", Maker = "Voss & Keller", Class = "HMG", Caliber = "13x99",
		Action = "Auto", Modes = { "Auto" }, Interval = 60 / 450, Emplacement = true,
		MagSize = 100, ChamberPlusOne = false, SpareMags = math.huge, OpenBolt = true,
		Reload = { Style = "Belt", Tactical = 6.5, Empty = 6.5 },
		Recoil = { Pitch = 0.5, Yaw = 0.35, Kick = 0.12, Roll = 0, Recover = 0.85 },
		Spread = { ADS = 5.0, Hip = 5.0 },
		ADSTime = 0, Draw = 0, Weight = 1, ZeroM = 400,
		Sound = "HMG",
		Traverse = 80, Elevation = { -12, 25 },
		Anim = {
			Trigger = { part = "trigger", deg = 10 },
			Bolt = { part = "bolt", travel = 0.6, openBolt = true },
			Cover = { part = "feed_cover", deg = 75 },
		},
	},
	-- IP Lauden (Imperial Compact). Rigged by ServerStorage.ArmoryTools.RigImport.
	FE1112 = {
		Name = "FE1112", Maker = "IP Lauden", Class = "Pistol", Caliber = "7.5x20",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.1,
		MagSize = 27, ChamberPlusOne = true, SpareMags = 3, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 1.9, Empty = 2.3 },
		Recoil = { Pitch = 2.1, Yaw = 0.9, Kick = 0.12, Roll = 3, Recover = 0.7 },
		Spread = { ADS = 7.0, Hip = 2.0 },
		ADSTime = 0.22, Draw = 0.45, Weight = 0.78, ZeroM = 25,
		Sound = "Pistol",
		Launcher = "FE1112_GL",
		Anim = {
			Bolt = { part = "bolt", travel = 0.0786 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(Vector3.new(-0.488, 0, -0.872), 1.0),
			-- under-barrel tube hinges at the front; negative = the rear drops (GunRig.rot Y)
			Launcher = { part = "launcher", deg = -28 },
		},
	},
	A220 = {
		Name = "A220", Maker = "IP Lauden", Class = "Pistol", Caliber = "7.5x20",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.12,
		MagSize = 9, ChamberPlusOne = true, SpareMags = 4, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 1.7, Empty = 2.1 },
		Recoil = { Pitch = 2.2, Yaw = 0.8, Kick = 0.11, Roll = 3, Recover = 0.7 },
		Spread = { ADS = 5.0, Hip = 2.2 },
		ADSTime = 0.2, Draw = 0.4, Weight = 0.72, ZeroM = 25,
		Sound = "Pistol",
		Anim = {
			Slide = { part = "slide", travel = 0.125 }, -- 35 mm
			Hammer = { part = "hammer", deg = -55 }, -- modelled down (decocked); fired = cocked (SA)
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(pistolMagDir(16), 1.0),
		},
	},
	S110 = {
		Name = "S110", Maker = "IP Lauden", Class = "Pistol", Caliber = "7.5x20",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.09,
		MagSize = 15, ChamberPlusOne = true, SpareMags = 3, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 1.8, Empty = 2.2 },
		Recoil = { Pitch = 2.6, Yaw = 1.2, Kick = 0.12, Roll = 4, Recover = 0.62 },
		Spread = { ADS = 9.0, Hip = 2.6 },
		ADSTime = 0.2, Draw = 0.38, Weight = 0.68, ZeroM = 25,
		Sound = "Pistol",
		Anim = {
			-- no slide: the internal bolt (rear cap = charging handle) runs back in the fixed upper
			Bolt = { part = "bolt", travel = 0.107 }, -- 30 mm
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(pistolMagDir(18), 1.0),
		},
	},
	Volkspistole = {
		Name = "Volkspistole", Maker = "Walther", Class = "Pistol", Caliber = "9mm",
		Action = "Semi", Modes = { "Semi" }, Interval = 0.13,
		MagSize = 8, ChamberPlusOne = true, SpareMags = 4, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 1.7, Empty = 2.1 },
		Recoil = { Pitch = 2.6, Yaw = 1.0, Kick = 0.13, Roll = 3.5, Recover = 0.65 },
		Spread = { ADS = 7.5, Hip = 2.4 },
		ADSTime = 0.2, Draw = 0.42, Weight = 0.75, ZeroM = 25,
		Sound = "Pistol",
		Anim = {
			Slide = { part = "slide", travel = 0.11 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(pistolMagDir(20), 1.0),
		},
	},
	-- Halden R-11 Warden (Ardent): turn-bolt, striker fired, 14-round tube loaded one round at a
	-- time through a side tray (brass cover slides forward). Ammo logic = revolver style.
	R11 = {
		Name = "R-11 Warden", Maker = "Halden Firearms", Class = "Rifle", Caliber = "11.4x40R",
		Action = "Bolt", Modes = { "Bolt" }, Interval = 1.0, CycleTime = 0.95,
		MagSize = 14, ChamberPlusOne = false, SpareRounds = 28, OpenBolt = false,
		Reload = { Style = "Revolver", Open = 0.6, PerRound = 0.62, Close = 0.5, CloseEmpty = 1.3 },
		Recoil = { Pitch = 4.2, Yaw = 1.1, Kick = 0.4, Roll = 4.5, Recover = 0.5 },
		Spread = { ADS = 2.5, Hip = 3.2 },
		ADSTime = 0.34, Draw = 0.75, Weight = 1.12, ZeroM = 100,
		Sound = "Rifle",
		Anim = {
			-- knob locked 80 deg right of vertical; lifts 30 deg, slides back 62 mm; the cocking
			-- piece rides back with it without turning. knob = ball centre from the bolt pivot (gun-db m)
			Bolt = { part = "bolt", travel = 0.062 / 0.28, turn = -30, follow = { "cocking_piece" },
				knob = Vector3.new(0, -0.02216, 0.0039) },
			Trigger = { part = "trigger", deg = 14 },
			Tray = { cover = "tray_cover", button = "tray_button", round = "round",
				coverTravel = 0.057, buttonTravel = 0.0015, roundLen = 0.052 },
		},
	},
	-- FE1112 Carbine: the FE1112 with a longer shroud, a longer launcher tube and a wooden stock;
	-- select-fire (owner, 2026-12-02). Shares the FE1112's launcher weapon.
	FE1112C = {
		Name = "FE1112 Carbine", Maker = "IP Lauden", Class = "Carbine", Caliber = "7.5x20",
		Action = "Select", Modes = { "Semi", "Auto" }, Interval = 60 / 750,
		MagSize = 27, ChamberPlusOne = true, SpareMags = 4, OpenBolt = false,
		Reload = { Style = "Mag", Tactical = 2.2, Empty = 2.6 },
		Recoil = { Pitch = 1.3, Yaw = 0.5, Kick = 0.14, Roll = 2, Recover = 0.65, AutoMult = 0.85 },
		Spread = { ADS = 4.5, Hip = 2.6 },
		ADSTime = 0.26, Draw = 0.55, Weight = 0.85, ZeroM = 50,
		Sound = "Pistol",
		Launcher = "FE1112_GL",
		Anim = {
			Bolt = { part = "bolt", travel = 0.0786 },
			Trigger = { part = "trigger", deg = 14 },
			Mag = mag(Vector3.new(-0.488, 0, -0.872), 1.0),
			Launcher = { part = "launcher", deg = -28 },
		},
	},
	-- The FE1112's single-shot 8 gauge tube. Fired with the Launcher key; never carried on its own.
	FE1112_GL = {
		Name = "FE1112 launcher", Maker = "IP Lauden", Class = "Launcher", Caliber = "8ga Buck",
		Action = "Single", Modes = { "Single" }, Interval = 0.9, Hidden = true,
		MagSize = 1, ChamberPlusOne = false, SpareRounds = 4, OpenBolt = false,
		Pellets = 12, PelletSpread = 3.2, -- degrees, cone half-angle
		Reload = { Style = "Launcher", Time = 2.0 },
		Recoil = { Pitch = 7.5, Yaw = 2.0, Kick = 0.3, Roll = 6, Recover = 0.55 },
		Spread = { ADS = 0, Hip = 0 },
		Muzzle = "LauncherMuzzle",
		Sound = "Shotgun",
	},
}

-- Short descriptions for the loadout screen (from the gun-db catalog entries).
local DESC = {
	R17 = "Straight-pull bolt-action service rifle, Ardent Arms, 1917. Fires 7.7x56 Ardent from a 10-round detachable box. Slow to cycle but hard-hitting and accurate at long range. Folding bipod (V over cover).",
	R29 = "Gas-operated, tilting-bolt self-loading infantry rifle, Voss & Keller, 1929. Fires 7.5x55 V&K from a 10-round box and carries a folding bipod (V over cover).",
	R36 = "Blowback carbine with an integral suppressor tube and folding stock, Ardent Arms, 1936. Quiet, with a small flash. The 8x33 round drops faster than full-power rifle rounds.",
	R36A = "Select-fire R-36 with a 30-round magazine and vertical foregrip, Ardent Arms, 1936. Integral suppressor; switch between semi and auto with X.",
	P14 = "Full-size, hammer-fired, short-recoil combat pistol, Halden Firearms, 1914. Holds 17 rounds of 9 mm in a double-stack magazine.",
	P27 = "Compact blowback officer's pistol with a fixed barrel and double action, Imperial Ordnance, 1927. Holds 8 rounds of 7.65 mm.",
	P35 = "Heavy single-action revolver with a gate-loaded cylinder, Voss & Keller, 1935. Powerful 7x46 Imperial. Reloads one round at a time; firing interrupts the reload.",
	MG18 = "Belt-fed, open-bolt light machine gun with a bipod, Ardent Arms, 1918. Feeds from a 50-round belt box. Rest the bipod on cover with V for controllable fire.",
	VX40 = "Experimental select-fire light machine gun, Voss & Keller, 1940. Fires 7.5x55 V&K from a 20-round box inserted from the left. Bipod: V over cover.",
	MG26 = "Water-cooled, belt-fed, recoil-operated medium machine gun on a folding tripod, Imperial Ordnance, 1926.",
	MG38 = "Air-cooled heavy machine gun firing 13x99 V&K from a 100-round belt, Voss & Keller, 1938.",
	FE1112 = "Blowback machine pistol for drivers and radiomen, IP Lauden. 27 rounds of 7.5x20 in an extended magazine, plus a single-shot 8 gauge buckshot tube under the barrel: G fires it, G again with the tube empty tips it open and loads a shell.",
	FE1112_GL = "Single-shot 8 gauge buckshot tube.",
	R11 = "Turn-bolt rifle, Halden Firearms. Big-bore 11.4x40R from a 14-round tube under the barrel, loaded one round at a time through a brass-covered side tray; firing stops the reload. Hits hard, drops fast.",
	A220 = "Double-action service pistol with a decocker, IP Lauden. 9 rounds of 7.5x20 in a single-stack magazine. Accurate and dependable.",
	S110 = "Cheap, mass-produced blowback pistol, IP Lauden. No slide: an internal bolt runs in a fixed upper. 15 rounds of 7.5x20; quick but loose.",
	Volkspistole = "Simplified stamped-steel emergency pistol, Walther, 1945. 8 rounds of 9 mm in a P38 magazine.",
	FE1112C = "Select-fire carbine version of the FE1112, IP Lauden: longer barrel, wooden stock, 27 rounds of 7.5x20, plus the single-shot 8 gauge tube (G fires; G again when empty reloads it). X switches semi / auto.",
}
-- Global handling feel (Config.Handling): slow every gun's ADS / draw / reload / cycle.
-- Applied here so the client animations and the server's busy timers use the same numbers.
local H = Config.Handling
for id, w in pairs(Weapons.List) do
	w.Id = id
	w.Desc = DESC[id] or ""
	if H then
		if w.ADSTime then
			w.ADSTime *= H.ADSTimeMult
		end
		if w.Draw then
			w.Draw *= H.DrawTimeMult
		end
		if w.CycleTime then
			w.CycleTime *= H.CycleTimeMult
		end
		if w.Reload then
			for k, v in pairs(w.Reload) do
				if type(v) == "number" then
					w.Reload[k] = v * H.ReloadTimeMult
				end
			end
		end
	end
end

function Weapons.get(id: string)
	return Weapons.List[id]
end

return Weapons
