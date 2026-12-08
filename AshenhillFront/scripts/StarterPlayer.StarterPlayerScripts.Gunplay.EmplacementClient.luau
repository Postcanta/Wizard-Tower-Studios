--[[
	EmplacementClient: poses every mounted MG from its replicated aim, and drives the
	one this player is manning: camera on the sights, mouse or right-stick traverse /
	elevation within the mount's limits, belt-fed automatic fire, and the Fire, Aim,
	Reload and Leave actions (keys in Controls).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Ballistics = require(Gunplay.Ballistics)
local Sounds = require(Gunplay.Sounds)
local AimNet = require(Gunplay.AimNet)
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

local EmplacementClient = {}

local mine = nil -- { Emp, W, VM, Yaw, Pitch, NextFire, BusyUntil, Loaded, LastSend }
local triggerHeld = false
local aimHeld = false
local AIM_TIME = 0.25
local STICK_RATE = math.rad(90) -- rad/s traverse at full right-stick deflection (hip)

EmplacementClient.AimAlpha = 0
EmplacementClient.BarrelDir = Vector3.new(0, 0, -1)
EmplacementClient.ShotOrigin = nil
local shake = Spring.new(7, 0.6)
local shotCounterBase = 1000000 -- separate id range from hand-held shots
local shotCounter = 0

local function empFolder()
	local gp = workspace:FindFirstChild("Gunplay")
	return gp and gp:FindFirstChild("Emplacements")
end

local function gunCFrame(emp: Model, yaw: number, pitch: number): CFrame
	local pivot = emp.Mount.Pivot.WorldCFrame
	local offset = emp:GetAttribute("GunOffset") or CFrame.new()
	return pivot * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * offset
end

local function clampAim(w, yaw, pitch)
	local half = math.rad((w.Traverse or 60) / 2)
	local el = w.Elevation or { -15, 20 }
	return math.clamp(yaw, -half, half), math.clamp(pitch, math.rad(el[1]), math.rad(el[2]))
end

local function setGunHidden(emp: Model, hidden: boolean)
	for _, p in ipairs(emp.Gun:GetDescendants()) do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end

local function enter(emp: Model)
	local id = emp:GetAttribute("WeaponId")
	local w = Weapons.get(id)
	local vm = Viewmodel.new(id, State.Loadout and State.Loadout.Faction)
	vm.Rig:SetVisible("mount", false)
	local reliefRest, reliefBack = vm.Rig:EyeRelief(w, 0.22)
	Fx.prepareMuzzle(vm.Rig:Attachment("Muzzle"))
	mine = {
		Emp = emp,
		W = w,
		VM = vm,
		Yaw = emp:GetAttribute("AimYaw") or 0,
		Pitch = emp:GetAttribute("AimPitch") or 0,
		NextFire = 0,
		BusyUntil = 0,
		LastSend = 0,
		Zero = Ballistics.zeroAngle(Ballistics.Calibers[w.Caliber], w.ZeroM or 300),
		SlideKick = 0,
		Aim = 0,
		Relief = math.max(reliefRest, reliefBack),
	}
	setGunHidden(emp, true)
	State.Mounted = emp
	State.emit("Mounted", true)
	camera.CameraType = Enum.CameraType.Scriptable
	UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
	-- stand the character behind the gun
	local char = player.Character
	if char and emp:FindFirstChild("Stand") then
		local look = (emp.Mount.Position - emp.Stand.Position) * Vector3.new(1, 0, 1)
		char:PivotTo(CFrame.lookAt(emp.Stand.Position + Vector3.new(0, 3, 0), emp.Stand.Position + Vector3.new(0, 3, 0) + look))
	end
end

local function exit()
	if not mine then
		return
	end
	setGunHidden(mine.Emp, false)
	mine.VM:Destroy()
	mine = nil
	triggerHeld = false
	aimHeld = false
	EmplacementClient.AimAlpha = 0
	EmplacementClient.ShotOrigin = nil
	State.Mounted = nil
	camera.CameraType = Enum.CameraType.Custom
	UIS.MouseBehavior = Enum.MouseBehavior.Default
	State.emit("Mounted", false)
end

function EmplacementClient.loaded(): number?
	return mine and (mine.Emp:GetAttribute("Loaded") or 0)
end

function EmplacementClient.busy(): boolean
	return mine ~= nil and os.clock() < mine.BusyUntil
end

local function fire(now)
	local emp = mine.Emp
	local w = mine.W
	local loaded = emp:GetAttribute("Loaded") or 0
	if loaded <= 0 then
		Sounds.play2D(Sounds.Mech.DryFire)
		mine.NextFire = now + 0.3
		return
	end
	shotCounter += 1
	local id = shotCounterBase + shotCounter
	local gcf = gunCFrame(emp, mine.Yaw, mine.Pitch)
	local eye = gcf * mine.VM.Rig:Attachment("ADS_Eye").Position
	local dir = CFrame.fromAxisAngle(gcf.RightVector, mine.Zero):VectorToWorldSpace(gcf.LookVector)
	-- firing without the sights is looser (no cheek weld, no sight picture)
	dir = Ballistics.spread(dir, Ballistics.moa(w.Spread.ADS) * (1 + 1.5 * (1 - mine.Aim)), rng)
	Remotes.Fire:FireServer(id, eye, dir, w and emp:GetAttribute("WeaponId"))
	Projectiles.fire(eye, dir, w.Caliber, { Local = true, ShotId = id, Tracer = shotCounter % 4 == 0, Ignore = { emp } })
	Sounds.play2D(Sounds.Shot[w.Sound], 1, rng:NextNumber(0.96, 1.04))
	Fx.muzzle(mine.VM.Rig:Attachment("Muzzle"), false, 1.4)
	local r = w.Recoil
	local ws = shake.f * 2 * math.pi
	shake:impulse(Vector3.new(math.rad(r.Pitch), math.rad(r.Yaw) * rng:NextNumber(-1, 1), 0) * ws * 1.5)
	mine.SlideKick = now
	emp:SetAttribute("Loaded", loaded - 1) -- local prediction; server value replicates back
	mine.NextFire = now + w.Interval
	local bolt = mine.VM.Rig:PivotWorld("bolt")
	if bolt then
		Fx.ejectCase(bolt, gcf.RightVector, w.Caliber == "13x99")
	end
end

local function update(dt: number)
	-- pose everyone else's emplacement guns from replicated aim
	local folder = empFolder()
	if folder then
		for _, emp in ipairs(folder:GetChildren()) do
			local complete = emp:IsA("Model") and emp:FindFirstChild("Gun") and emp:FindFirstChild("Mount")
			if complete and (not mine or mine.Emp ~= emp) then
				local yaw = emp:GetAttribute("AimYaw") or 0
				local pitch = emp:GetAttribute("AimPitch") or 0
				emp.Gun:PivotTo(gunCFrame(emp, yaw, pitch))
			end
			-- did the server put us on this gun?
			if complete and emp:GetAttribute("Occupant") == player.UserId and not mine then
				enter(emp)
			end
		end
	end
	if not mine then
		return
	end
	local emp = mine.Emp
	if emp:GetAttribute("Occupant") ~= player.UserId or not emp.Parent then
		exit()
		return
	end
	local now = os.clock()
	-- The camera is Scriptable while mounted, so Roblox's camera code stops locking the
	-- mouse. Keep it locked and read the movement directly every frame.
	UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
	local delta = UIS:GetMouseDelta()
	if delta.Magnitude > 0 then
		local sens = UserSettings():GetService("UserGameSettings").MouseSensitivity * 0.0035
		mine.Yaw, mine.Pitch = clampAim(mine.W, mine.Yaw - delta.X * sens, mine.Pitch - delta.Y * sens)
	end
	local stick = Controls.lookStick()
	if stick.Magnitude > 0 then
		-- slower on the sights so small corrections are possible
		local rate = STICK_RATE * (1 - 0.6 * mine.Aim) * dt
		mine.Yaw, mine.Pitch = clampAim(mine.W, mine.Yaw - stick.X * rate, mine.Pitch + stick.Y * rate)
	end
	if triggerHeld and now >= mine.NextFire and now >= mine.BusyUntil then
		fire(now)
	end
	shake:step(dt)
	-- aim down the sights with right mouse; otherwise the head sits up and behind the gun
	mine.Aim = math.clamp(mine.Aim + (aimHeld and 1 or -1) * dt / AIM_TIME, 0, 1)
	local a = mine.Aim * mine.Aim * (3 - 2 * mine.Aim)
	local gcf = gunCFrame(emp, mine.Yaw, mine.Pitch)
	local eyeLocal = mine.VM.Rig:Attachment("ADS_Eye").Position
	-- sit back along the sight line far enough that no moving part reaches the camera
	local viewLocal = eyeLocal + Vector3.new(0, 0, mine.Relief)
	local hipLocal = eyeLocal + Vector3.new(0.3, 0.75, 1.5)
	local camPos = gcf * hipLocal:Lerp(viewLocal, a)
	local camCF = CFrame.new(camPos) * gcf.Rotation * CFrame.Angles(shake.p.X * (0.6 + 0.4 * a), shake.p.Y, 0)
	camera.CFrame = camCF
	local zoom = 1 + 0.35 * a
	camera.FieldOfView = 2 * math.deg(math.atan(math.tan(math.rad(Config.Camera.FOV) / 2) / zoom))
	EmplacementClient.AimAlpha = a
	EmplacementClient.BarrelDir = gcf.LookVector
	EmplacementClient.ShotOrigin = gcf * eyeLocal
	-- animate trigger / bolt on the local copy
	local A = mine.W.Anim
	local rig = mine.VM.Rig
	if A.Trigger then
		rig:SetOffset(A.Trigger.part, triggerHeld and GunRig.rot("Y", A.Trigger.deg) or nil)
	end
	local kp = (now - mine.SlideKick) / math.min(0.09, mine.W.Interval * 0.8)
	local kick = (kp >= 0 and kp < 1) and math.sin(math.pi * kp) or 0
	if A.Bolt then
		rig:SetOffset(A.Bolt.part, GunRig.back(A.Bolt.travel * (A.Bolt.openBolt and (1 - kick) or kick)))
	end
	if A.BoltRot then
		rig:SetOffset(A.BoltRot.part, GunRig.rot("Y", A.BoltRot.deg * kick))
	end
	if A.Cover then
		local reloading = now < mine.BusyUntil
		rig:SetOffset(A.Cover.part, reloading and GunRig.rot("Y", A.Cover.deg) or nil)
	end
	mine.VM:Render(gcf * CFrame.new(0, 0, 0) * CFrame.new(-shake.p.Y * 0.2, shake.p.X * 0.3, shake.p.X * 0.6), camCF)
	if now - mine.LastSend > 1 / 20 then
		mine.LastSend = now
		AimNet.send(mine.Pitch, 0, mine.Yaw)
	end
end

function EmplacementClient.init()
	Controls.on("Fire", function(begin)
		if not begin then
			triggerHeld = false
			return false
		end
		if not mine then
			return false
		end
		triggerHeld = true
		return true
	end)
	Controls.on("Aim", function(begin)
		if not begin then
			aimHeld = false
			return false
		end
		if not mine then
			return false
		end
		aimHeld = true
		return true
	end)
	Controls.on("Reload", function(begin)
		if not begin or not mine then
			return false
		end
		local w = mine.W
		if os.clock() >= mine.BusyUntil and (mine.Emp:GetAttribute("Loaded") or 0) < w.MagSize then
			mine.BusyUntil = os.clock() + w.Reload.Empty
			Remotes.Reload:FireServer()
			Sounds.play2D(Sounds.Mech.MagOut)
			task.delay(w.Reload.Empty * 0.7, function()
				Sounds.play2D(Sounds.Mech.MagIn)
			end)
			State.emit("Notify", "Reloading belt...")
		end
		return true
	end)
	Controls.on("Leave", function(begin)
		if not begin or not mine then
			return false
		end
		Remotes.MountLeave:FireServer()
		return true
	end)
	RunService:BindToRenderStep("GunplayEmplacement", Enum.RenderPriority.Camera.Value + 2, update)
end

function EmplacementClient.forceExit()
	exit()
end

return EmplacementClient
