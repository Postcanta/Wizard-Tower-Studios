--[[
	WeaponController (client): the hands-on part of the gunplay.

	Actions (keys in Controls): Fire, Aim (hold), Reload, FireMode, Bipod, CheckAmmo, Launcher,
	Primary / Secondary (1 / 2) and SwitchWeapon (gamepad Y). Hold breath is the
	Sprint action while aiming (handled by Movement, which sets State.HoldingBreath).

	Every frame the gun is placed relative to the camera from: hip/ADS blend, sway,
	weapon inertia, recoil springs, walk bob, sprint / reload / draw poses and
	wall push-back. Bullets leave the camera along the barrel's real direction,
	so sway and recoil move where the round goes.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Ballistics = require(Gunplay.Ballistics)
local Sounds = require(Gunplay.Sounds)
local Remotes = Gunplay.Remotes

local State = require(script.Parent.State)
local Spring = require(script.Parent.Spring)
local GunRig = require(script.Parent.GunRig)
local Viewmodel = require(script.Parent.Viewmodel)
local Projectiles = require(script.Parent.Projectiles)
local Fx = require(script.Parent.Fx)
local Controls = require(script.Parent.Controls)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rng = Random.new()

local WeaponController = {}

local ammo = {} -- [slot] = { Id, Loaded, Mags, Rounds, GL? } (predicted; server snapshot wins)
local cur = nil -- current weapon runtime
local shotCounter = 0
local triggerHeld = false
local aimHeld = false
local aimAlpha = 0
local sprintAlpha = 0
local t0 = os.clock()

local H = Config.Handling
local camKick = Spring.new(H.CameraKick.Freq, H.CameraKick.Damp)
local lastKick = Vector3.zero
local vmPos = Spring.new(H.ViewmodelPos.Freq, H.ViewmodelPos.Damp)
local vmRot = Spring.new(H.ViewmodelRot.Freq, H.ViewmodelRot.Damp)
local inertia = Spring.new(H.Inertia.Freq, H.Inertia.Damp)
local moveLag = Spring.new(H.MoveLag.Freq, H.MoveLag.Damp)
local pushBack = 0
local lastCamLook = nil
local bobT = 0
local bobAmtS = 0 -- smoothed bob strength (fades in / out instead of snapping)
local camBobS = 0 -- smoothed camera bob strength (0 still, 1 walking, 2 sprinting)
local camBobPitch = 0 -- pitch bob applied last frame (pitch is applied as a delta)
local aimSmooth = 0 -- ADS blend after the extra settle smoothing
local lastLanded = nil -- State.LandedAt we've already dipped the gun for

-- exponential approach factor, frame-rate independent
local function approach(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

WeaponController.HandleCF = CFrame.new()
WeaponController.BarrelDir = Vector3.new(0, 0, -1)

---------------------------------------------------------------- helpers
local function seg(t, a, b)
	return math.clamp((t - a) / (b - a), 0, 1)
end
-- smootherstep: zero velocity AND acceleration at both ends, so every animation
-- eases in and out with weight instead of starting / stopping abruptly
local function smooth(x)
	return x * x * x * (x * (x * 6 - 15) + 10)
end
local function fovFor(zoom)
	local base = math.rad(Config.Camera.FOV)
	return math.deg(2 * math.atan(math.tan(base / 2) / zoom))
end

local function rigPartWorld(rig, name: string, offset: CFrame?): CFrame?
	local e = rig.Parts[name]
	if not e then
		return nil
	end
	return rig.CFrame * e.C0 * (offset or CFrame.identity) * e.C1i
end

local function handOn(rig, worldPos: Vector3): CFrame
	-- hand at a point on the gun, palm toward it, knuckles forward
	local g = rig.CFrame
	return CFrame.lookAt(worldPos - g.UpVector * 0.08, worldPos - g.UpVector * 0.08 + g.LookVector, -g.RightVector)
end

local function weaponMode()
	if not cur then
		return nil
	end
	return cur.W.Modes[cur.ModeIndex]
end

function WeaponController.current()
	return cur
end

function WeaponController.ammo(slot)
	return ammo[slot or (cur and cur.Slot)]
end

function WeaponController.modeName()
	local m = weaponMode()
	if m == "Bolt" then
		return "BOLT"
	elseif m == "Single Action" then
		return "SINGLE ACTION"
	end
	return m and string.upper(m) or ""
end

---------------------------------------------------------------- animation timeline
-- anim = { Start, Dur, Fn(t, out), Done(), Fired = {} }
local function play(dur: number, fn, done)
	if not cur then
		return
	end
	cur.Anim = { Start = os.clock(), Dur = math.max(dur, 0.01), Fn = fn, Done = done, Fired = {} }
end

local function once(anim, key, cond, fn)
	if cond and not anim.Fired[key] then
		anim.Fired[key] = true
		fn()
	end
end

---------------------------------------------------------------- ammo prediction
local function predictMagSwap(ws, w)
	local tactical = ws.Loaded > 0
	local chambered = (tactical and w.ChamberPlusOne and not w.OpenBolt) and 1 or 0
	if w.SpareMags == math.huge then
		ws.Loaded = w.MagSize + chambered
		return
	end
	if #ws.Mags == 0 then
		return
	end
	table.sort(ws.Mags, function(a, b)
		return a > b
	end)
	local inMag = ws.Loaded - chambered
	local newMag = table.remove(ws.Mags, 1)
	if inMag > 0 then
		table.insert(ws.Mags, inMag)
	end
	ws.Loaded = newMag + chambered
end

local function canMagReload(ws, w): boolean
	if w.Reload.Style == "Revolver" then
		return ws.Loaded < w.MagSize and ws.Rounds > 0
	end
	if #ws.Mags == 0 then
		return false
	end
	local chambered = (ws.Loaded > 0 and w.ChamberPlusOne and not w.OpenBolt) and 1 or 0
	local best = 0
	for _, m in ipairs(ws.Mags) do
		best = math.max(best, m)
	end
	return (ws.Loaded - chambered) < best
end

---------------------------------------------------------------- equip / unequip
local function destroyCurrent()
	if cur then
		cur.VM:Destroy()
		cur = nil
	end
	aimHeld = false
	triggerHeld = false
	State.Aiming = false
	State.Bipod = false
end

local function equip(slot: number)
	local ws = ammo[slot]
	if not ws then
		return
	end
	if cur and cur.Slot == slot then
		return
	end
	if cur and cur.Anim and cur.Anim.Blocking then
		return
	end
	destroyCurrent()
	local w = Weapons.get(ws.Id)
	local vm = Viewmodel.new(ws.Id, State.Loadout and State.Loadout.Faction)
	local eye = vm.Rig:Attachment("ADS_Eye").Position
	local hipDelta
	if w.Class == "Pistol" then
		hipDelta = Vector3.new(0.32, -0.42, 0.35)
	elseif w.Class == "LMG" then
		hipDelta = Vector3.new(0.5, -0.55, 0.1)
	else
		hipDelta = Vector3.new(0.45, -0.47, 0.12)
	end
	cur = {
		Slot = slot,
		Id = ws.Id,
		W = w,
		Cal = Ballistics.Calibers[w.Caliber],
		VM = vm,
		Rig = vm.Rig,
		ModeIndex = 1,
		ADS = CFrame.new(-eye),
		Hip = CFrame.new(-eye + hipDelta) * CFrame.Angles(0, math.rad(-2), math.rad(-3)),
		NextFire = 0,
		DrawStart = os.clock(),
		ReadyAt = os.clock() + w.Draw,
		CycleUntil = 0,
		SlideKick = 0,
		Anim = nil,
		Out = nil,
		Reloading = false,
		RevolverInterrupt = false,
		Zero = Ballistics.zeroAngle(Ballistics.Calibers[w.Caliber], w.ZeroM or 100),
		Muzzle = vm.Rig:Attachment("Muzzle"),
		GL = w.Launcher and Weapons.get(w.Launcher) or nil,
	}
	-- heavier guns respond more slowly: spring frequency falls with sqrt(weight)
	local heavy = 1 / math.sqrt(math.max(w.Weight or 1, 0.5))
	vmPos.f = H.ViewmodelPos.Freq * heavy
	vmRot.f = H.ViewmodelRot.Freq * heavy
	inertia.f = H.Inertia.Freq * heavy
	moveLag.f = H.MoveLag.Freq * heavy
	if cur.GL then
		cur.GLMuzzle = vm.Rig:Attachment(cur.GL.Muzzle or "Muzzle") or cur.Muzzle
		Fx.prepareMuzzle(cur.GLMuzzle)
	end
	-- eye relief keeps bolts / slides out of the camera (see GunRig:EyeRelief)
	cur.ReliefRest, cur.ReliefBack = vm.Rig:EyeRelief(w, 0.22)
	cur.Relief = cur.ReliefRest
	local moving = w.Anim.Bolt or w.Anim.Slide
	cur.ReliefPart = moving and moving.part
	cur.ReliefTravel = moving and moving.travel or 0
	Fx.prepareMuzzle(cur.Muzzle)
	Remotes.Equip:FireServer(slot)
	Sounds.play2D(Sounds.Mech.Draw)
	State.emit("WeaponChanged")
end

function WeaponController.equip(slot: number)
	equip(slot)
end

function WeaponController.holster()
	destroyCurrent()
	State.emit("WeaponChanged")
end

-- New snapshot from the server.
function WeaponController.applyLoadout(snap)
	local changed = false
	for i, ws in ipairs(snap.Weapons) do
		if not ammo[i] or ammo[i].Id ~= ws.Id then
			changed = true
		end
		ammo[i] = { Id = ws.Id, Loaded = ws.Loaded, Mags = ws.Mags, Rounds = ws.Rounds, GL = ws.GL }
	end
	for i = #snap.Weapons + 1, #ammo do
		ammo[i] = nil
		changed = true
	end
	if changed and cur then
		destroyCurrent()
	end
	State.emit("AmmoChanged")
end

function WeaponController.onSpawn()
	destroyCurrent()
	if ammo[1] then
		equip(1)
	end
end

function WeaponController.onDeath()
	destroyCurrent()
	ammo = {}
end

---------------------------------------------------------------- reload animations
local function magReload()
	local ws = ammo[cur.Slot]
	local w = cur.W
	local empty = ws.Loaded == 0
	local dur = empty and w.Reload.Empty or w.Reload.Tactical
	local magA = w.Anim.Mag
	local belt = w.Reload.Style == "Belt"
	local cover = w.Anim.Cover
	local boltA = w.Anim.Bolt or w.Anim.Slide
	cur.Reloading = true
	Remotes.Reload:FireServer()
	-- phase marks (fractions of dur)
	local P = belt and { tilt = 0.1, out0 = 0.25, out1 = 0.4, swap = 0.45, in0 = 0.5, in1 = 0.65, cover0 = 0.12, cover1 = 0.22, close0 = 0.7, close1 = 0.78, bolt0 = 0.82, bolt1 = 0.92 }
		or { tilt = 0.12, out0 = 0.12, out1 = 0.28, swap = 0.45, in0 = 0.47, in1 = 0.72, bolt0 = 0.76, bolt1 = 0.9 }
	play(dur, function(t, out, anim)
		out.Pose = smooth(seg(t, 0, P.tilt)) * (1 - smooth(seg(t, 0.9, 1)))
		local dist = magA and magA.dist or 1
		local m = 0
		if t < P.out0 then
			m = 0
		elseif t < P.out1 then
			m = dist * smooth(seg(t, P.out0, P.out1))
		elseif t < P.swap then
			m = dist + dist * 1.6 * seg(t, P.out1, P.swap)
		elseif t < P.in0 + (P.in1 - P.in0) * 0.6 then
			m = dist * 2.6 - dist * 1.6 * smooth(seg(t, P.in0 - 0.02, P.in0 + (P.in1 - P.in0) * 0.6))
		else
			m = dist * (1 - smooth(seg(t, P.in0 + (P.in1 - P.in0) * 0.6, P.in1)))
		end
		if magA then
			out.Offsets.mag = GunRig.slide(magA.dir, m)
			out.Visible.mag = not (t > P.swap - 0.02 and t < P.swap + 0.03)
		end
		if belt and cover then
			local c = smooth(seg(t, P.cover0, P.cover1)) * (1 - smooth(seg(t, P.close0, P.close1)))
			out.Offsets.feed_cover = GunRig.rot("Y", cover.deg * c)
		end
		-- left hand path
		local magCF = magA and rigPartWorld(cur.Rig, "mag", out.Offsets.mag)
		local target, blend = nil, 0
		if belt and t < P.out0 then
			local c = rigPartWorld(cur.Rig, "feed_cover", out.Offsets.feed_cover)
			target = c and handOn(cur.Rig, c.Position)
			blend = smooth(seg(t, 0.02, P.cover0))
		elseif t < P.in1 + 0.02 and magCF then
			target = handOn(cur.Rig, magCF.Position)
			blend = belt and 1 or smooth(seg(t, 0.02, P.out0))
		elseif belt and t < P.close1 then
			local c = rigPartWorld(cur.Rig, "feed_cover", out.Offsets.feed_cover)
			target = c and handOn(cur.Rig, c.Position)
			blend = 1
		elseif empty and boltA and t < P.bolt1 then
			local back = smooth(seg(t, P.bolt0 + 0.02, P.bolt0 + 0.05)) * (1 - smooth(seg(t, P.bolt1 - 0.04, P.bolt1)))
			local off = GunRig.back(boltA.travel * back)
			out.Offsets[boltA.part] = off
			local b = rigPartWorld(cur.Rig, boltA.part, off)
			target = b and handOn(cur.Rig, b.Position)
			blend = 1
		else
			target = magCF and handOn(cur.Rig, magCF.Position) or nil
			blend = 1 - smooth(seg(t, empty and P.bolt1 or P.in1, (empty and P.bolt1 or P.in1) + 0.1))
		end
		out.Hands.Left = target
		out.Blend.Left = blend
		once(anim, "out", t >= P.out0, function()
			Sounds.play2D(Sounds.Mech.MagOut)
		end)
		once(anim, "in", t >= P.in1, function()
			Sounds.play2D(Sounds.Mech.MagIn)
			predictMagSwap(ws, w)
			State.emit("AmmoChanged")
		end)
		if empty then
			once(anim, "rack", t >= P.bolt0 + 0.03, function()
				Sounds.play2D(Sounds.Mech.BoltBack)
			end)
			once(anim, "rel", t >= P.bolt1 - 0.03, function()
				Sounds.play2D(Sounds.Mech.BoltForward)
			end)
		end
	end, function()
		cur.Reloading = false
	end)
	cur.Anim.Blocking = true
end

local revolverRound -- forward declaration

local function revolverClose()
	local w = cur.W
	play(w.Reload.Close, function(t, out)
		out.Pose = 1 - smooth(seg(t, 0.4, 1))
		out.Offsets.loading_gate = GunRig.rot("Z", w.Anim.Gate.deg * (1 - smooth(seg(t, 0, 0.5))))
		out.Hands.Left = nil
	end, function()
		cur.Reloading = false
	end)
end

revolverRound = function()
	local ws = ammo[cur.Slot]
	local w = cur.W
	if cur.RevolverInterrupt or ws.Loaded >= w.MagSize or ws.Rounds <= 0 then
		return revolverClose()
	end
	Remotes.Reload:FireServer()
	play(w.Reload.PerRound, function(t, out, anim)
		out.Pose = 1
		out.Offsets.loading_gate = GunRig.rot("Z", w.Anim.Gate.deg)
		out.Offsets.ejector_lever = GunRig.rot("Y", w.Anim.Ejector.deg * math.sin(math.pi * seg(t, 0, 0.45)))
		local gate = rigPartWorld(cur.Rig, "loading_gate", out.Offsets.loading_gate)
		if gate then
			local away = cur.Rig.CFrame:VectorToWorldSpace(Vector3.new(0.4, -0.3, 0.2))
			local k = math.sin(math.pi * seg(t, 0.35, 1))
			out.Hands.Left = handOn(cur.Rig, gate.Position + away * (1 - k))
			out.Blend.Left = 1
		end
		once(anim, "rnd", t >= 0.8, function()
			Sounds.play2D(Sounds.Mech.Round)
			ws.Loaded += 1
			ws.Rounds -= 1
			State.emit("AmmoChanged")
		end)
	end, revolverRound)
	cur.Anim.Blocking = true
end

local function revolverReload()
	local w = cur.W
	cur.Reloading = true
	cur.RevolverInterrupt = false
	play(w.Reload.Open, function(t, out, anim)
		out.Pose = smooth(seg(t, 0, 0.6))
		out.Offsets.loading_gate = GunRig.rot("Z", w.Anim.Gate.deg * smooth(seg(t, 0.3, 1)))
		local gate = rigPartWorld(cur.Rig, "loading_gate", out.Offsets.loading_gate)
		out.Hands.Left = gate and handOn(cur.Rig, gate.Position) or nil
		out.Blend.Left = smooth(seg(t, 0, 0.6))
		once(anim, "gate", t >= 0.5, function()
			Sounds.play2D(Sounds.Mech.Hammer)
		end)
	end, revolverRound)
	cur.Anim.Blocking = true
end

---------------------------------------------------------------- turn-bolt helpers
-- Bolt offset: pulled back by travel * back, turned about the bore by turn * lift (gun-db X,
-- right-hand; R-11: negative lifts the knob). Follow parts (cocking piece) slide but don't turn.
local function boltOffset(boltA, back: number, lift: number, out)
	local slide = GunRig.back(boltA.travel * back)
	local off = slide
	if boltA.turn then
		off = slide * GunRig.rot("X", boltA.turn * lift)
	end
	out.Offsets[boltA.part] = off
	for _, f in ipairs(boltA.follow or {}) do
		out.Offsets[f] = slide
	end
	return off
end

-- Where the hand works the bolt: the knob (boltA.knob, gun-db metres from the bolt pivot,
-- locked position) when given, else the bolt itself. Also returns the bolt part's CFrame.
local function boltGrip(boltA, off: CFrame): (Vector3?, CFrame?)
	local b = rigPartWorld(cur.Rig, boltA.part, off)
	if not b then
		return nil, nil
	end
	if boltA.knob then
		local e = cur.Rig.Parts[boltA.part]
		local knob = cur.Rig.CFrame * e.C0 * off * CFrame.new(Weapons.dbToHandle(boltA.knob) / Config.STUD_M)
		return knob.Position, b
	end
	return b.Position, b
end

---------------------------------------------------------------- side-tray tube reload (R-11)
-- Anim.Tray = { cover, button, round, coverTravel, buttonTravel, roundLen } (lengths in metres). Ammo works like a
-- revolver (Reload.Style = "Revolver": one round per request); this is only the animation:
-- press the button, slide the cover forward, put each round in the tray and thumb it forward
-- into the tube, slide the cover shut, and work the bolt if the rifle was empty.
local FWD = Vector3.new(1, 0, 0)
-- where the right hand fetches each round from (a pouch low on the right), gun-db metres from the
-- round's place in the tray
local TRAY_POUCH = Vector3.new(-0.04, -0.02, -0.17)
local TRAY_ENTRY = Vector3.new(0, -0.07, -0.05)
local trayRound -- forward declaration

-- The left hand stays on the forend and holds the rifle the whole time (no Hands.Left override);
-- the right hand leaves the wrist and does the work. The rifle rolls ~63 deg over to the left about
-- the grip, muzzle a little up, so the tray on the right side faces up toward the eye.
local function trayPose(): CFrame
	local p = cur.Hip.Position
	return CFrame.new(p) * CFrame.new(-0.25, 0, -0.05) * CFrame.Angles(0.3, -0.1, 1.1) * CFrame.new(-p)
end

-- right hand target for this frame: eases in from where the previous phase left it (rig space),
-- and remembers where it ends so the next phase can pick it up
local function trayHand(out, t: number, target: Vector3, ease: number)
	local rig = cur.Rig
	local from = cur.TrayHandFrom and rig.CFrame:PointToWorldSpace(cur.TrayHandFrom)
	local p = from and from:Lerp(target, smooth(seg(t, 0, ease))) or target
	out.Hands.Right = handOn(rig, p)
	cur.TrayHandEnd = rig.CFrame:PointToObjectSpace(p)
end

local function trayPhaseStart()
	cur.TrayHandFrom = cur.TrayHandEnd
end

local function trayClose()
	local w = cur.W
	local T = w.Anim.Tray
	local boltA = w.Anim.Bolt
	local rack = cur.TrayRack and ammo[cur.Slot].Loaded > 0
	local dur = rack and (w.Reload.CloseEmpty or w.Reload.Close + 0.8) or w.Reload.Close
	local h1 = rack and 0.1 or 0.2 -- hand back from the pouch to the cover's front edge
	local c1 = rack and 0.3 or 0.75 -- cover shut by this fraction
	trayPhaseStart()
	play(dur, function(t, out, anim)
		out.ReloadPose = cur.TrayPose
		out.Offsets[T.cover] = GunRig.slide(FWD, T.coverTravel / Config.STUD_M * (1 - smooth(seg(t, h1, c1))))
		out.Pose = 1 - smooth(seg(t, rack and 0.86 or 0.45, 1))
		local cv = rigPartWorld(cur.Rig, T.cover, out.Offsets[T.cover])
		-- thumb on the cover's front edge, pushing it back
		local edge = cv and (cv.Position + cur.Rig.CFrame.LookVector * (T.coverTravel * 0.5 / Config.STUD_M))
		local at = edge
		local blend = 1 - smooth(seg(t, c1, c1 + 0.2))
		if rack then
			-- then over to the knob: lift, back, forward, down
			local u = seg(t, 0.34, 1)
			local lift = smooth(seg(u, 0, 0.18)) * (1 - smooth(seg(u, 0.74, 0.9)))
			local back = smooth(seg(u, 0.2, 0.42)) * (1 - smooth(seg(u, 0.48, 0.7)))
			local off = boltOffset(boltA, back, lift, out)
			local p = boltGrip(boltA, off)
			if p and edge then
				at = edge:Lerp(p, smooth(seg(t, c1, 0.34)))
			end
			blend = 1 - smooth(seg(t, 0.92, 1))
			once(anim, "rack", u >= 0.3, function()
				Sounds.play2D(Sounds.Mech.BoltBack)
			end)
			once(anim, "rel", u >= 0.6, function()
				Sounds.play2D(Sounds.Mech.BoltForward)
			end)
		end
		if at then
			trayHand(out, t, at, h1)
		end
		out.Blend.Right = blend
		once(anim, "shut", t >= c1 * 0.9, function()
			Sounds.play2D(Sounds.Mech.MagIn, 0.8, 1.15)
		end)
	end, function()
		cur.Reloading = false
		cur.TrayHandFrom, cur.TrayHandEnd = nil, nil
	end)
end

trayRound = function()
	local ws = ammo[cur.Slot]
	local w = cur.W
	local T = w.Anim.Tray
	if cur.RevolverInterrupt or ws.Loaded >= w.MagSize or ws.Rounds <= 0 then
		return trayClose()
	end
	Remotes.Reload:FireServer()
	trayPhaseStart()
	play(w.Reload.PerRound, function(t, out, anim)
		out.Pose = 1
		out.ReloadPose = cur.TrayPose
		out.Offsets[T.cover] = GunRig.slide(FWD, T.coverTravel / Config.STUD_M)
		-- the right hand takes a round from the pouch, lays it in the tray from the right and
		-- thumbs it forward through the carrier well into the tube (gun-db metres)
		local a = smooth(seg(t, 0.15, 0.36))
		local b = smooth(seg(t, 0.34, 0.55))
		local push = smooth(seg(t, 0.6, 0.84))
		local db = (TRAY_POUCH:Lerp(TRAY_ENTRY, a)) * (1 - b) + FWD * (T.roundLen * 1.2 * push)
		out.Offsets[T.round] = GunRig.slide(db, 1 / Config.STUD_M)
		out.Visible[T.round] = t > 0.12 and t < 0.86
		local r = rigPartWorld(cur.Rig, T.round, out.Offsets[T.round])
		local pouch = rigPartWorld(cur.Rig, T.round, GunRig.slide(TRAY_POUCH, 1 / Config.STUD_M))
		if r and pouch then
			local look = cur.Rig.CFrame.LookVector
			-- carry the round by its body, then thumb it from its base; back to the pouch after
			local grip = r.Position - look * (T.roundLen * 0.5 / Config.STUD_M) * smooth(seg(t, 0.55, 0.62))
			local at = grip:Lerp(pouch.Position, smooth(seg(t, 0.84, 1)))
			trayHand(out, t, at, 0.15)
			out.Blend.Right = 1
		end
		once(anim, "rnd", t >= 0.8, function()
			Sounds.play2D(Sounds.Mech.Round)
			ws.Loaded += 1
			ws.Rounds -= 1
			State.emit("AmmoChanged")
		end)
	end, trayRound)
	cur.Anim.Blocking = true
end

local function trayReload()
	local w = cur.W
	local T = w.Anim.Tray
	cur.Reloading = true
	cur.RevolverInterrupt = false
	cur.TrayRack = ammo[cur.Slot].Loaded == 0 -- empty: work the bolt after closing
	cur.TrayPose = trayPose()
	cur.TrayHandFrom, cur.TrayHandEnd = nil, nil
	play(w.Reload.Open, function(t, out, anim)
		out.Pose = smooth(seg(t, 0, 0.5))
		out.ReloadPose = cur.TrayPose
		local press = math.sin(math.pi * seg(t, 0.15, 0.45))
		out.Offsets[T.button] = GunRig.slide(Vector3.new(0, 1, 0), (T.buttonTravel or 0.0015) / Config.STUD_M * press)
		out.Offsets[T.cover] = GunRig.slide(FWD, T.coverTravel / Config.STUD_M * smooth(seg(t, 0.35, 0.9)))
		local btn = rigPartWorld(cur.Rig, T.button, out.Offsets[T.button])
		local cv = rigPartWorld(cur.Rig, T.cover, out.Offsets[T.cover])
		if btn and cv then
			-- right hand off the wrist: press the release button, then thumb the cover forward
			-- from its rear edge
			local rear = cv.Position - cur.Rig.CFrame.LookVector * (T.coverTravel * 0.5 / Config.STUD_M)
			trayHand(out, t, btn.Position:Lerp(rear, smooth(seg(t, 0.3, 0.4))), 0.1)
		end
		out.Blend.Right = smooth(seg(t, 0, 0.2))
		once(anim, "btn", t >= 0.3, function()
			Sounds.play2D(Sounds.Mech.Selector)
		end)
		once(anim, "open", t >= 0.6, function()
			Sounds.play2D(Sounds.Mech.MagOut, 0.8, 1.15)
		end)
	end, trayRound)
	cur.Anim.Blocking = true
end

function WeaponController.reload()
	if not cur or cur.Anim or os.clock() < cur.ReadyAt then
		return
	end
	local ws = ammo[cur.Slot]
	if not ws or not canMagReload(ws, cur.W) then
		return
	end
	if cur.W.Reload.Style == "Revolver" then
		if cur.W.Anim.Tray then
			trayReload()
		else
			revolverReload()
		end
	else
		magReload()
	end
end

---------------------------------------------------------------- cycling after a shot
local function boltCycle()
	local w = cur.W
	local boltA = w.Anim.Bolt
	-- working the bolt takes you off the sights; holding RMB brings you back after
	cur.Cycling = true
	local turn = boltA.turn ~= nil
	play(w.CycleTime, function(t, out, anim)
		local back, lift = 0, 0
		if turn then
			-- turn-bolt: lift the knob, pull back, push forward, turn it down
			lift = smooth(seg(t, 0.12, 0.26)) * (1 - smooth(seg(t, 0.7, 0.82)))
			back = smooth(seg(t, 0.27, 0.46)) * (1 - smooth(seg(t, 0.5, 0.68)))
		else
			back = smooth(seg(t, 0.25, 0.5)) * (1 - smooth(seg(t, 0.55, 0.8)))
		end
		local off = boltOffset(boltA, back, lift, out)
		local p, b = boltGrip(boltA, off)
		out.Hands.Right = p and handOn(cur.Rig, p) or nil
		if turn then
			out.Blend.Right = smooth(seg(t, 0, 0.12)) * (1 - smooth(seg(t, 0.84, 1)))
		else
			out.Blend.Right = smooth(seg(t, 0, 0.25)) * (1 - smooth(seg(t, 0.8, 1)))
		end
		once(anim, "back", t >= 0.3, function()
			Sounds.play2D(Sounds.Mech.BoltBack)
		end)
		once(anim, "case", t >= 0.45, function()
			if b then
				Fx.ejectCase(b, cur.Rig.CFrame.RightVector, false)
			end
		end)
		once(anim, "fwd", t >= 0.62, function()
			Sounds.play2D(Sounds.Mech.BoltForward)
		end)
	end, function()
		if cur then
			cur.Cycling = false
		end
	end)
end

local function hammerCycle()
	local w = cur.W
	play(w.CycleTime, function(t, out, anim)
		out.Offsets.hammer = GunRig.rot("Y", w.Anim.Hammer.deg * smooth(seg(t, 0.2, 0.85)))
		once(anim, "cock", t >= 0.8, function()
			Sounds.play2D(Sounds.Mech.Hammer)
		end)
	end, nil)
end

---------------------------------------------------------------- firing
local function applyRecoil(r)
	r = r or cur.W.Recoil
	local mult = 1
	if weaponMode() == "Auto" and r.AutoMult then
		mult *= r.AutoMult
	end
	if State.Bipod then
		mult *= r.BipodMult or 0.3
	end
	if State.Prone then
		mult *= 0.7
	elseif State.Crouching then
		mult *= 0.85
	end
	local pitch = math.rad(r.Pitch) * mult * rng:NextNumber(0.85, 1.15)
	local yaw = math.rad(r.Yaw) * mult * rng:NextNumber(-1, 1)
	local keep = 1 - r.Recover
	-- the unrecovered part moves the aim for good
	camera.CFrame = camera.CFrame * CFrame.Angles(pitch * keep, yaw * keep, 0)
	-- the recovered part kicks and settles back
	local w = camKick.f * 2 * math.pi
	camKick:impulse(Vector3.new(pitch * r.Recover, yaw * r.Recover, 0) * w * 1.7)
	-- impulse sized so the spring peaks near the given displacement
	local wp = vmPos.f * 2 * math.pi
	vmPos:impulse(Vector3.new(rng:NextNumber(-0.02, 0.02), 0.015, r.Kick) * mult * wp * 1.7)
	local wr = vmRot.f * 2 * math.pi
	vmRot:impulse(Vector3.new(pitch * 1.3, yaw * 0.8, math.rad(r.Roll) * rng:NextNumber(-1, 1)) * wr * 1.6)
end

local function fireOnce(): boolean
	local ws = ammo[cur.Slot]
	local w = cur.W
	if ws.Loaded <= 0 then
		Sounds.play2D(Sounds.Mech.DryFire)
		return false
	end
	ws.Loaded -= 1
	shotCounter += 1

	local hcf = WeaponController.HandleCF
	local barrel = hcf.LookVector
	local dir = CFrame.fromAxisAngle(hcf.RightVector, cur.Zero):VectorToWorldSpace(barrel)
	local spread = Ballistics.moa(w.Spread.ADS) * aimAlpha + math.rad(w.Spread.Hip) * (1 - aimAlpha)
	if State.Moving then
		spread *= 1.5
	end
	dir = Ballistics.spread(dir, spread, rng)
	local origin = camera.CFrame.Position

	Remotes.Fire:FireServer(shotCounter, origin, dir, cur.Id)
	local tracer = (w.Class == "LMG" or w.Class == "HMG") and shotCounter % 4 == 0
	Projectiles.fire(origin, dir, w.Caliber, { Local = true, ShotId = shotCounter, Tracer = tracer })

	Sounds.play2D(Sounds.Shot[w.Sound], 1, rng:NextNumber(0.96, 1.04))
	Fx.muzzle(cur.Muzzle, w.Suppressed, w.Class == "Pistol" and 0.6 or 1)
	applyRecoil()
	cur.SlideKick = os.clock()

	if w.Action == "Bolt" then
		task.delay(0.12, function()
			if cur and cur.W.Action == "Bolt" and not cur.Anim then
				boltCycle()
			end
		end)
	elseif w.Action == "Revolver" then
		hammerCycle()
	else
		local port = rigPartWorld(cur.Rig, (w.Anim.Slide and "slide") or "bolt")
		if port then
			Fx.ejectCase(port, cur.Rig.CFrame.RightVector, w.Caliber == "13x99")
		end
	end
	State.emit("AmmoChanged")
	State.emit("Fired")
	return true
end

---------------------------------------------------------------- under-barrel launcher
-- The tube hinges at its front: the rear drops (Anim.Launcher.deg) to load a shell.
local function launcherRear(rig, off: CFrame?): Vector3?
	local e = rig.Parts.launcher
	if not e then
		return nil
	end
	local s = e.Part.Size
	local len = math.max(s.X, s.Y, s.Z) * 0.9
	return rig.CFrame * (e.C0 * (off or CFrame.identity) * CFrame.new(0, 0, len)).Position
end

local function launcherReload()
	local ws = ammo[cur.Slot]
	local gl = ws and ws.GL
	local g = cur.GL
	if not gl or not g or gl.Loaded >= g.MagSize or gl.Spare <= 0 then
		return false
	end
	local A = cur.W.Anim.Launcher
	local spent = gl.Loaded == 0 -- the fired case comes out when the tube tips open
	-- roll the gun over to the left about its own grip (not the camera) so the tube
	-- under the barrel is in view, and lift it a little toward the centre
	local p = cur.Hip.Position
	local pose = CFrame.new(p) * CFrame.new(-0.1, 0.1, 0.05) * CFrame.Angles(0.3, 0.15, -0.85) * CFrame.new(-p)
	cur.Reloading = true
	Remotes.Reload:FireServer("GL")
	play(g.Reload.Time, function(t, out, anim)
		out.Pose = smooth(seg(t, 0, 0.15)) * (1 - smooth(seg(t, 0.88, 1)))
		out.ReloadPose = pose
		local open = smooth(seg(t, 0.12, 0.24)) * (1 - smooth(seg(t, 0.78, 0.86)))
		local off = A and GunRig.rot("Y", A.deg * open) or nil
		if A then
			out.Offsets[A.part] = off
		end
		local rear = launcherRear(cur.Rig, off)
		if rear then
			-- hand: to the tube, away for a fresh shell, back to push it in, close the tube
			local g0 = cur.Rig.CFrame
			local away = g0:VectorToWorldSpace(Vector3.new(0.35, -0.45, 0.35))
			local k = 0
			if t > 0.34 and t < 0.66 then
				k = math.sin(math.pi * seg(t, 0.34, 0.66))
			end
			-- shell goes in along the tube from behind
			local push = g0:VectorToWorldSpace(Vector3.new(0, 0, 0.18)) * (1 - smooth(seg(t, 0.6, 0.74)))
			local at = rear + away * k + (t > 0.55 and t < 0.76 and push or Vector3.zero)
			out.Hands.Left = handOn(cur.Rig, at)
			out.Blend.Left = smooth(seg(t, 0, 0.14)) * (1 - smooth(seg(t, 0.86, 0.98)))
		end
		once(anim, "open", t >= 0.2, function()
			Sounds.play2D(Sounds.Mech.BoltBack, 1, 0.8)
		end)
		once(anim, "eject", t >= 0.26, function()
			if spent and rear then
				Fx.ejectCase(CFrame.new(rear), -cur.Rig.CFrame.UpVector * 0.3 + cur.Rig.CFrame.LookVector * -0.4, true)
			end
		end)
		once(anim, "shell", t >= 0.72, function()
			Sounds.play2D(Sounds.Mech.Round, 1, 0.75)
			gl.Loaded += 1
			gl.Spare -= 1
			State.emit("AmmoChanged")
		end)
		once(anim, "close", t >= 0.84, function()
			Sounds.play2D(Sounds.Mech.BoltForward, 1, 0.8)
		end)
	end, function()
		cur.Reloading = false
	end)
	cur.Anim.Blocking = true
	return true
end

local function fireLauncher(): boolean
	local ws = ammo[cur.Slot]
	local gl = ws and ws.GL
	local g = cur.GL
	if gl.Loaded <= 0 then
		return false
	end
	gl.Loaded -= 1
	-- one shot id per pellet; the server and other clients rebuild the pattern from the first
	local base = shotCounter + 1
	shotCounter += g.Pellets
	local hcf = WeaponController.HandleCF
	local dir = hcf.LookVector
	local origin = camera.CFrame.Position
	Remotes.Fire:FireServer(base, origin, dir, g.Id)
	for i, d in ipairs(Ballistics.pellets(dir, g.Pellets, math.rad(g.PelletSpread), base)) do
		Projectiles.fire(origin, d, g.Caliber, { Local = true, ShotId = base + i - 1 })
	end
	Sounds.play2D(Sounds.Shot[g.Sound], 1, rng:NextNumber(0.96, 1.04))
	Fx.muzzle(cur.GLMuzzle, false, 1.4)
	applyRecoil(g.Recoil)
	State.emit("AmmoChanged")
	State.emit("Fired")
	return true
end

local function canFire(now): boolean
	if not cur or State.MenuOpen or State.Downed or State.Mounted then
		return false
	end
	if now < cur.ReadyAt or now < cur.NextFire then
		return false
	end
	if cur.Anim then
		return false
	end
	if os.clock() < (State.StanceBusyUntil or 0) then
		return false -- going prone / getting up
	end
	if State.Sprinting or sprintAlpha > 0.35 then
		return false
	end
	return true
end

local function tryFire(now)
	if not canFire(now) then
		return
	end
	if fireOnce() then
		cur.NextFire = now + cur.W.Interval
	else
		cur.NextFire = now + 0.25
	end
end

---------------------------------------------------------------- input
-- Hand-held weapon actions only apply on foot with the menu closed; otherwise they
-- return false so the same button can reach the mounted gun (EmplacementClient).
local function onFoot(): boolean
	return not State.MenuOpen and not State.Mounted
end

local function onFire(begin: boolean): boolean?
	if not begin then
		triggerHeld = false
		return false
	end
	if not onFoot() then
		return false
	end
	triggerHeld = true
	if cur and cur.Reloading and cur.W.Reload.Style == "Revolver" then
		cur.RevolverInterrupt = true
		return true
	end
	tryFire(os.clock())
	return true
end

local function onAim(begin: boolean): boolean?
	if not begin then
		aimHeld = false
		return false
	end
	if not onFoot() then
		return false
	end
	aimHeld = true
	return true
end

-- one-shot actions: run fn on press when on foot
local function press(fn: () -> ())
	return function(begin: boolean): boolean?
		if not begin or not onFoot() then
			return false
		end
		fn()
		return true
	end
end

-- Launcher key: fire the tube, or tip it open and load a shell when it is empty.
local function onLauncher()
	if not cur or not cur.GL then
		return
	end
	local ws = ammo[cur.Slot]
	if not ws or not ws.GL then
		return
	end
	local now = os.clock()
	if ws.GL.Loaded > 0 then
		if canFire(now) and fireLauncher() then
			cur.NextFire = now + cur.GL.Interval
		end
	elseif not cur.Anim and now >= cur.ReadyAt and not State.Sprinting then
		if not launcherReload() then
			Sounds.play2D(Sounds.Mech.DryFire)
			State.emit("Notify", "No shells left")
		end
	end
end

local function cycleFireMode()
	if cur and #cur.W.Modes > 1 and not cur.Anim then
		cur.ModeIndex = cur.ModeIndex % #cur.W.Modes + 1
		Sounds.play2D(Sounds.Mech.Selector)
		State.emit("ModeChanged")
	end
end

local function switchWeapon()
	local from = cur and cur.Slot or 1
	local to = from % 2 + 1
	if ammo[to] then
		equip(to)
	end
end

---------------------------------------------------------------- bipod
-- V over a wall, sandbags or the ground: the legs swing down and the gun settles so
-- the feet sit on the surface (the view is raised or lowered to match). While mounted:
-- traverse is limited, recoil and sway drop, and moving or losing the surface folds it.
local bipodShift = 0 -- vertical camera offset that seats the feet on the surface
local BIPOD_TIME = 0.35
local BIPOD_YAW = math.rad(40)
local BIPOD_PITCH = { math.rad(-25), math.rad(20) }

local function legOffset(leg, deployedByDefault: boolean, alpha: number): CFrame
	if deployedByDefault then
		-- modelled deployed: stowed = remove splay, then fold forward
		local stowed = GunRig.rot("Y", leg.fold) * GunRig.rot("X", -leg.splay)
		return stowed:Lerp(CFrame.identity, alpha)
	end
	-- modelled folded: deployed = fold down, then splay out
	local deployed = GunRig.rot("X", leg.splay) * GunRig.rot("Y", leg.fold)
	return CFrame.identity:Lerp(deployed, alpha)
end

-- Lowest point of the deployed legs, in Handle space.
local function bipodFootLocal(rig, bip): Vector3?
	local sum, n, minY = Vector3.zero, 0, math.huge
	for legName, leg in pairs(bip.legs) do
		local e = rig.Parts[legName]
		if e then
			local cf = e.C0 * legOffset(leg, bip.deployedByDefault, 1) * e.C1i
			local h = e.Part.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						minY = math.min(minY, (cf * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)).Y)
					end
				end
			end
			sum += cf.Position
			n += 1
		end
	end
	if n == 0 then
		return nil
	end
	local mid = sum / n
	return Vector3.new(mid.X, minY, mid.Z)
end

local bipodParams = RaycastParams.new()
bipodParams.FilterType = Enum.RaycastFilterType.Exclude

local function surfaceUnder(footWorld: Vector3): RaycastResult?
	local ignore = { camera, Fx.Folder }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local guns = workspace:FindFirstChild("GunplayWorldGuns")
	if guns then
		table.insert(ignore, guns)
	end
	bipodParams.FilterDescendantsInstances = ignore
	-- the surface may be up to 2.2 studs above or below where the feet hang now
	local hit = workspace:Raycast(footWorld + Vector3.new(0, 2.2, 0), Vector3.new(0, -4.4, 0), bipodParams)
	if hit and hit.Normal.Y > 0.6 then
		return hit
	end
	return nil
end

local function footFor(c)
	if c.BipodFoot == nil then
		c.BipodFoot = bipodFootLocal(c.Rig, c.W.Anim.Bipod) or false
	end
	return c.BipodFoot or nil
end

local function setBipod(on: boolean)
	if State.Bipod == on then
		return
	end
	State.Bipod = on
	if cur then
		cur.BipodStart = os.clock()
	end
	Sounds.play2D(Sounds.Mech.Selector, 1.2, on and 0.7 or 0.85)
	State.emit("BipodChanged")
end

function WeaponController.toggleBipod()
	if not cur or not cur.W.Anim.Bipod then
		return
	end
	if State.Bipod then
		setBipod(false)
		return
	end
	if State.Sprinting or State.MenuOpen then
		return
	end
	local footLocal = footFor(cur)
	if not footLocal then
		return
	end
	-- look for a surface under the feet, or a little ahead of them along the barrel
	local found = nil
	for step = 0, 5 do
		local probe = footLocal + Vector3.new(0, 0, -0.3 * step)
		if surfaceUnder(WeaponController.HandleCF * probe) then
			found = probe
			break
		end
	end
	if not found then
		State.emit("Notify", "Nothing to rest the bipod on")
		return
	end
	cur.BipodRest = found
	local look = camera.CFrame.LookVector
	cur.BipodYaw = math.atan2(-look.X, -look.Z)
	cur.BipodPos = player.Character and player.Character:GetPivot().Position or Vector3.zero
	setBipod(true)
end

-- Seats the feet on the surface every frame and keeps the aim inside the bipod's arc.
local function updateBipod(dt: number)
	local target = 0
	if State.Bipod and cur and cur.W.Anim.Bipod then
		local footLocal = cur.BipodRest or footFor(cur)
		local char = player.Character
		local moved = cur.BipodPos and char and ((char:GetPivot().Position - cur.BipodPos) * Vector3.new(1, 0, 1)).Magnitude > 1.2
		-- the gun shifts a little between hip and sights; search around the rest point
		local hit, probe = nil, nil
		if footLocal then
			for _, dz in ipairs({ 0, -0.3, 0.3, -0.6, 0.6 }) do
				probe = footLocal + Vector3.new(0, 0, dz)
				hit = surfaceUnder(WeaponController.HandleCF * probe)
				if hit then
					break
				end
			end
		end
		if moved or not hit or State.Sprinting then
			setBipod(false)
		else
			local foot = WeaponController.HandleCF * probe
			target = math.clamp(bipodShift + (hit.Position.Y - foot.Y), -2.2, 2.2)
			-- traverse / elevation arc around where it was set down
			local cf = camera.CFrame
			local look = cf.LookVector
			local yaw = math.atan2(-look.X, -look.Z)
			local diff = (yaw - cur.BipodYaw + math.pi) % (2 * math.pi) - math.pi
			local pitch = math.asin(math.clamp(look.Y, -1, 1))
			local cd = math.clamp(diff, -BIPOD_YAW, BIPOD_YAW)
			local cp = math.clamp(pitch, BIPOD_PITCH[1], BIPOD_PITCH[2])
			if cd ~= diff or cp ~= pitch then
				camera.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, cur.BipodYaw + cd, 0) * CFrame.Angles(cp, 0, 0)
			end
		end
	end
	bipodShift += (target - bipodShift) * math.min(1, dt * 10)
	if math.abs(bipodShift) < 0.002 and target == 0 then
		bipodShift = 0
	end
	-- Movement owns Humanoid.CameraOffset (stance + this shift)
	State.BipodShift = bipodShift
end

---------------------------------------------------------------- per-frame posing
local function partPose(now, out)
	local w = cur.W
	local ws = ammo[cur.Slot]
	local A = w.Anim
	local offs = out.Offsets
	if A.Trigger and offs[A.Trigger.part] == nil and triggerHeld then
		offs[A.Trigger.part] = GunRig.rot("Y", A.Trigger.deg)
	end
	local kickPhase = (now - cur.SlideKick) / math.min(0.09, w.Interval * 0.8)
	local kick = (kickPhase >= 0 and kickPhase < 1) and math.sin(math.pi * kickPhase) or 0
	local empty = ws and ws.Loaded == 0
	if A.Slide and offs.slide == nil then
		local back = (empty and not cur.Reloading) and 1 or kick
		offs.slide = GunRig.back(A.Slide.travel * back)
	end
	if A.Bolt and offs[A.Bolt.part] == nil and w.Action ~= "Bolt" then
		local back
		if A.Bolt.openBolt then
			back = 1 - kick -- open bolt rests to the rear and slams forward to fire
		else
			back = (empty and not cur.Reloading) and 1 or kick
		end
		offs[A.Bolt.part] = GunRig.back(A.Bolt.travel * back)
	end
	if A.Hammer and offs.hammer == nil then
		offs.hammer = GunRig.rot("Y", A.Hammer.deg)
	end
	if A.Selector then
		offs[A.Selector.part] = GunRig.rot("Y", A.Selector.deg[weaponMode()] or 0)
	end
	if A.Bipod then
		local k = math.clamp((now - (cur.BipodStart or 0)) / BIPOD_TIME, 0, 1)
		k = k * k * (3 - 2 * k)
		local alpha = State.Bipod and k or (1 - k)
		for legName, leg in pairs(A.Bipod.legs) do
			offs[legName] = legOffset(leg, A.Bipod.deployedByDefault, alpha)
		end
	end
end

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude

local function update(dt: number)
	local now = os.clock()
	-- camera recoil (delta of the recovering spring)
	camKick:step(dt)
	local kickDelta = camKick.p - lastKick
	lastKick = camKick.p
	if kickDelta.Magnitude > 0 then
		camera.CFrame = camera.CFrame * CFrame.Angles(kickDelta.X, kickDelta.Y, 0)
	end
	updateBipod(dt)
	-- lean roll (Movement sets it; the camera module rebuilds the view without
	-- roll each frame, so it is applied fresh every frame)
	local roll = State.LeanRoll or 0
	if roll ~= 0 and not State.Mounted and not State.DebugView then
		camera.CFrame = camera.CFrame * CFrame.Angles(0, 0, roll)
	end

	-- camera head bob: a slight dip each step, a little sway, stronger when
	-- sprinting. Shares bobT with the gun bob so head and gun step together.
	-- Height and roll are rebuilt by the camera module every frame, so they are
	-- applied fresh; pitch carries over between frames, so it goes on as a delta.
	do
		local H = Config.Handling
		bobT += dt * (State.Sprinting and H.BobSprintRate or H.BobWalkRate)
		local mv = State.MoveVel or Vector3.zero
		local speedK = math.clamp(Vector3.new(mv.X, 0, mv.Z).Magnitude / H.CamBobFullSpeed, 0, 1)
		local target = 0
		if State.Moving and not State.Mounted and not State.DebugView then
			target = (State.Sprinting and 2 or 1) * speedK
		end
		camBobS += (target - camBobS) * approach(H.BobBlend, dt)
		-- blend walk -> sprint profile by strength
		local wk, sk = math.min(camBobS, 1), math.max(camBobS - 1, 0)
		local Wb, Sb = H.CamBobWalk, H.CamBobSprint
		local height = Wb.Height * wk + (Sb.Height - Wb.Height) * sk
		local pitchA = Wb.Pitch * wk + (Sb.Pitch - Wb.Pitch) * sk
		local rollA = Wb.Roll * wk + (Sb.Roll - Wb.Roll) * sk
		local adsK = 1 - (1 - H.CamBobADSMult) * (cur and aimSmooth or 0)
		local c = math.cos(bobT)
		local dip = -c * c * height * adsK -- lowest at each footfall
		local pitch = -math.sin(2 * bobT) * pitchA * adsK
		local sway = math.sin(bobT) * rollA * adsK
		camera.CFrame = camera.CFrame * CFrame.new(0, dip, 0) * CFrame.Angles(pitch - camBobPitch, 0, sway)
		camBobPitch = pitch
	end

	if not cur then
		camera.FieldOfView = Config.Camera.FOV
		return
	end
	local w = cur.W
	local camCF = camera.CFrame

	-- automatic fire
	if triggerHeld and weaponMode() == "Auto" then
		tryFire(now)
	end


	-- run the active animation
	local out = { Offsets = {}, Visible = {}, Hands = {}, Blend = { Left = 0, Right = 0 }, Pose = 0, AimMult = 1 }
	if cur.Anim then
		local anim = cur.Anim
		local t = (now - anim.Start) / anim.Dur
		anim.Fn(math.min(t, 1), out, anim)
		if t >= 1 then
			cur.Anim = nil
			if anim.Done then
				anim.Done()
			end
		end
	end
	if not cur then
		return
	end
	partPose(now, out)
	for name in pairs(cur.Rig.Parts) do
		cur.Rig:SetOffset(name, out.Offsets[name])
	end
	local ws = ammo[cur.Slot]
	if cur.Rig.Parts.mag then
		local vis = out.Visible.mag
		if vis == nil then
			vis = true
		end
		cur.Rig:SetVisible("mag", vis)
	end
	-- the loose round (R-11 tray) only shows while it is being loaded
	local tray = cur.W.Anim.Tray
	if tray and cur.Rig.Parts[tray.round] then
		cur.Rig:SetVisible(tray.round, out.Visible[tray.round] == true)
	end
	cur.VM.HandTarget.Left = out.Hands.Left
	cur.VM.HandTarget.Right = out.Hands.Right
	cur.VM.HandBlend.Left = out.Hands.Left and out.Blend.Left or 0
	cur.VM.HandBlend.Right = out.Hands.Right and out.Blend.Right or 0

	-- aim
	local wantAim = aimHeld and not State.Sprinting and not cur.Reloading and not cur.Cycling and now >= cur.ReadyAt - 0.1
	State.Aiming = wantAim
	local rate = 1 / math.max(w.ADSTime, 0.05)
	aimAlpha = math.clamp(aimAlpha + (wantAim and rate or -rate) * dt, 0, 1)
	-- settle smoothing on top of the eased curve: letting go of RMB halfway up no
	-- longer snaps direction, the gun decelerates and drifts back down
	aimSmooth += (smooth(aimAlpha) - aimSmooth) * approach(H.AimSettle, dt)
	local aim = aimSmooth * out.AimMult
	sprintAlpha = math.clamp(sprintAlpha + (State.Sprinting and H.SprintIn or -H.SprintOut) * dt, 0, 1)

	-- FOV
	local zoom = 1 + ((w.Class == "Pistol" and Config.Camera.PistolADSZoom or Config.Camera.ADSZoom) - 1) * aim
	if State.HoldingBreath and aim > 0.5 then
		zoom *= Config.Camera.HoldBreathZoom
	end
	local targetFov = fovFor(zoom)
	camera.FieldOfView += (targetFov - camera.FieldOfView) * approach(H.FovRate, dt)

	-- sway
	local S = Config.Sway
	local amp = (S.HipBase + (S.ADSBase - S.HipBase) * aim) * (w.Weight or 1)
	if State.Moving then
		amp *= S.MovingMult
	end
	if State.Prone then
		amp *= S.ProneMult
	elseif State.Crouching then
		amp *= S.CrouchMult
	end
	if State.Stamina < 40 then
		amp *= 1 + (S.LowStaminaMult - 1) * (1 - State.Stamina / 40)
	end
	if State.HoldingBreath then
		amp *= S.HoldBreathMult
	end
	if State.Bipod then
		amp *= S.BipodMult
	end
	amp *= 1 + (S.SuppressedMult - 1) * State.Suppression
	local tt = now - t0
	local swayX = (math.noise(tt * 0.38, 3.1) + 0.35 * math.sin(tt * 1.05)) * math.rad(amp)
	local swayY = (math.noise(7.7, tt * 0.33) * 1.2 + 0.25 * math.sin(tt * 0.7)) * math.rad(amp)

	-- inertia: the gun lags behind camera turns by a fixed time (InertiaLag), so the
	-- feel is the same at any frame rate; heavier guns lag more, aiming tucks it in
	local look = camCF.LookVector
	if lastCamLook then
		local localDelta = camCF:VectorToObjectSpace(lastCamLook)
		local lag = H.InertiaLag * (w.Weight or 1) * (1 - (1 - H.InertiaADSMult) * aim)
		local k = lag / math.max(dt, 1 / 240)
		inertia.t = Vector3.new(
			math.clamp(localDelta.Y * k, -H.InertiaMax.Pitch, H.InertiaMax.Pitch),
			math.clamp(-localDelta.X * k, -H.InertiaMax.Yaw, H.InertiaMax.Yaw),
			0
		)
	end
	lastCamLook = look
	-- landing from a jump: the gun drops and the muzzle dips, then the springs recover
	if State.LandedAt and State.LandedAt ~= lastLanded then
		lastLanded = State.LandedAt
		local dip = Config.Inertia.LandingDip * (1 - 0.5 * aim)
		vmPos:impulse(Vector3.new(0, -dip, 0.03) * (vmPos.f * 2 * math.pi) * 1.7)
		vmRot:impulse(Vector3.new(-math.rad(2.5) * (1 - 0.5 * aim), 0, 0) * (vmRot.f * 2 * math.pi) * 1.6)
	end
	inertia:step(dt)
	vmPos:step(dt)
	vmRot:step(dt)

	-- movement lag: the gun drifts against the way you walk / strafe and settles
	-- Movement publishes our smoothed ground velocity (State.MoveVel)
	local vel = State.MoveVel or Vector3.zero
	local lv = camCF:VectorToObjectSpace(Vector3.new(vel.X, 0, vel.Z))
	local moveK2 = H.MoveLagAmount * (1 - 0.75 * aim) * (w.Weight or 1)
	moveLag.t = Vector3.new(math.clamp(-lv.X * moveK2, -0.15, 0.15), 0, math.clamp(-lv.Z * moveK2, -0.1, 0.15))
	moveLag:step(dt)

	-- walk bob: smooth figure-eight step cycle that fades in / out with movement
	local bobTarget = State.Moving and (State.Sprinting and 1.8 or 1) or 0
	bobAmtS += (bobTarget - bobAmtS) * approach(H.BobBlend, dt) -- bobT advances with the camera bob above
	local bobAmt = bobAmtS * (1 - 0.8 * aim)
	local BA = H.BobAmount * bobAmt
	local c = math.cos(bobT)
	local bob = CFrame.new(math.sin(bobT) * BA, -c * c * BA * 0.9, 0)
		* CFrame.Angles(math.sin(2 * bobT) * 0.25 * BA, 0, math.sin(bobT) * 0.6 * BA)
	-- breathing: slow rise and fall, stronger when winded, almost gone holding breath
	local winded = 1 - math.clamp(State.Stamina / Config.Stamina.Max, 0, 1)
	local breathK = H.BreathAmount * (1 - 0.67 * aim) * (1 + 1.5 * winded) * (State.HoldingBreath and 0.15 or 1)
	local br = math.sin(tt * H.BreathRate * (1 + 0.6 * winded)) * breathK
	bob = bob * CFrame.new(0, br, 0) * CFrame.Angles(br * 0.35, 0, 0)
	-- sway roll from strafing
	bob = bob * CFrame.new(moveLag.p) * CFrame.Angles(0, 0, moveLag.p.X * 0.9)
	-- lean inertia: while the lean is moving, the gun trails behind it and rolls
	-- a little against it, then catches up as the lean settles
	local leanV = State.LeanVel or 0
	local leanK = 1 - 0.5 * aim
	bob = bob
		* CFrame.new(-leanV * Config.Inertia.LeanGunShift * leanK, 0, 0)
		* CFrame.Angles(0, 0, leanV * Config.Inertia.LeanGunRoll * leanK)

	-- eye relief: grows while the bolt / slide is pulled back (cheek comes off the stock)
	local boltFrac = 0
	local boltOff = cur.ReliefPart and cur.Rig.Offsets[cur.ReliefPart]
	if boltOff and cur.ReliefTravel > 0 then
		boltFrac = math.clamp(boltOff.Position.Z / cur.ReliefTravel, 0, 1)
	end
	local reliefTarget = cur.ReliefRest + (cur.ReliefBack - cur.ReliefRest) * boltFrac
	if reliefTarget > cur.Relief then
		cur.Relief = reliefTarget -- never let a part reach the camera, even for one frame
	else
		cur.Relief += (reliefTarget - cur.Relief) * math.min(1, dt * 12)
	end

	-- base pose
	local base = CFrame.new(0, 0, -cur.Relief) * cur.Hip:Lerp(cur.ADS, aim)
	local drawK = 1 - smooth(math.clamp((now - cur.DrawStart) / math.max(w.Draw, 0.1), 0, 1))
	local sprintPose = CFrame.new(-0.2, -0.25, 0.1) * CFrame.Angles(-0.45, 0.6, 0.25)
	local reloadPose = out.ReloadPose or CFrame.new(0.05, -0.08, 0.12) * CFrame.Angles(0.15, 0.12, 0.4)
	local drawPose = CFrame.new(0, -1.1, 0.3) * CFrame.Angles(-0.9, 0.3, 0)
	local posture = CFrame.identity:Lerp(sprintPose, smooth(sprintAlpha) * (1 - out.Pose))
		* CFrame.identity:Lerp(reloadPose, out.Pose)
		* CFrame.identity:Lerp(drawPose, drawK)

	-- wall push-back: pull the gun in when the muzzle would clip into walls
	local muzzleLocal = base * cur.Muzzle.Position
	local reachDist = -muzzleLocal.Z
	wallParams.FilterDescendantsInstances = { camera, player.Character, Fx.Folder }
	local hit = workspace:Raycast(camCF.Position, look * math.max(reachDist, 0.5), wallParams)
	local wantPush = hit and math.clamp(reachDist - hit.Distance, 0, 2) or 0
	pushBack += (wantPush - pushBack) * math.min(1, dt * 14)

	local recoilPos = vmPos.p
	local recoilRot = vmRot.p
	local handleCF = camCF
		* CFrame.Angles(inertia.p.X + swayX, inertia.p.Y + swayY, 0)
		* CFrame.new(0, -pushBack * 0.25, pushBack)
		* CFrame.Angles(-pushBack * 0.35, 0, 0)
		* bob
		* posture
		* CFrame.new(recoilPos)
		* CFrame.Angles(recoilRot.X, recoilRot.Y, recoilRot.Z)
		* base
	WeaponController.HandleCF = handleCF
	WeaponController.BarrelDir = handleCF.LookVector
	WeaponController.AimAlpha = aim
	-- the Studio third-person debug view shows the body's rifle instead
	local vmParent = (not State.DebugView) and camera or nil
	if cur.VM.Folder.Parent ~= vmParent then
		cur.VM.Folder.Parent = vmParent
	end
	cur.VM:Render(handleCF, camCF)
end

function WeaponController.init()
	Controls.on("Fire", onFire)
	Controls.on("Aim", onAim)
	Controls.on("Reload", press(function()
		WeaponController.reload()
	end))
	Controls.on("Primary", press(function()
		equip(1)
	end))
	Controls.on("Secondary", press(function()
		equip(2)
	end))
	Controls.on("SwitchWeapon", press(switchWeapon))
	Controls.on("FireMode", press(cycleFireMode))
	Controls.on("Bipod", press(function()
		WeaponController.toggleBipod()
	end))
	Controls.on("Launcher", press(onLauncher))
	Controls.on("CheckAmmo", press(function()
		State.emit("CheckAmmo")
	end))
	RunService:BindToRenderStep("GunplayWeapon", Enum.RenderPriority.Camera.Value + 1, update)
end

return WeaponController
