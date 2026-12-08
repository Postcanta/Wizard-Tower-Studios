--[[
	ThirdPerson (client): how OTHER players look and sound.
	For each character with a Weapon attribute this client builds a local copy of the
	gun, holds it at the shoulder pointing where that player aims (AimNet broadcast),
	bends the torso and head to match (and tips the upper body for their lean), and
	pulls both hands onto the grips with IKControl. Joints are posed through
	Stances.poseJoint (the rig's joints are AnimationConstraints: C0 is read-only).
	Also plays their shots. The server sends each shot only as far as needed
	(ShotNet): ShotFx = full effects (muzzle flash, report, simulated bullet with
	tracer, impacts and suppression); ShotReport = batched distant reports only
	(delayed muffled sound and, within FLASH_RANGE, the muzzle flash).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Sounds = require(Gunplay.Sounds)
local Ballistics = require(Gunplay.Ballistics)
local AimNet = require(Gunplay.AimNet)
local ShotNet = require(Gunplay.ShotNet)
local Stances = require(Gunplay.Stances)
local Remotes = Gunplay.Remotes

local GunRig = require(script.Parent.GunRig)
local State = require(script.Parent.State)
local Projectiles = require(script.Parent.Projectiles)
local Fx = require(script.Parent.Fx)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local ThirdPerson = {}

local folder = Instance.new("Folder")
folder.Name = "GunplayWorldGuns"
folder.Parent = workspace

local rigs = {} -- [Model character] = { Rig, Id, IK = {}, Waist, Neck, WaistC0, NeckC0 }

local function cleanup(char: Model)
	local r = rigs[char]
	if not r then
		return
	end
	if r.Rig then
		r.Rig:Destroy()
	end
	for _, ik in pairs(r.IK) do
		ik:Destroy()
	end
	local function restore(base)
		return base
	end
	if r.Waist and r.Waist.Parent then
		Stances.poseJoint(r.Waist, restore)
	end
	if r.Neck and r.Neck.Parent then
		Stances.poseJoint(r.Neck, restore)
	end
	rigs[char] = nil
end

local function makeIK(char: Model, side: string, target: Attachment): IKControl?
	local hum = char:FindFirstChildOfClass("Humanoid")
	local upper = char:FindFirstChild(side .. "UpperArm")
	local hand = char:FindFirstChild(side .. "Hand")
	local torso = char:FindFirstChild("UpperTorso")
	if not hum or not upper or not hand or not torso then
		return nil
	end
	local pole = torso:FindFirstChild("GunplayPole" .. side)
	if not pole then
		pole = Instance.new("Attachment")
		pole.Name = "GunplayPole" .. side
		pole.Position = Vector3.new(side == "Right" and 2 or -2, -1.5, 0.5)
		pole.Parent = torso
	end
	local ik = Instance.new("IKControl")
	ik.Name = "GunplayIK" .. side
	ik.Type = Enum.IKControlType.Transform
	ik.ChainRoot = upper
	ik.EndEffector = hand
	ik.Target = target
	ik.Pole = pole
	ik.SmoothTime = 0.03
	ik.Weight = 1
	ik.Parent = hum
	return ik
end

local function ensure(char: Model, weaponId: string)
	local r = rigs[char]
	if r and r.Id == weaponId then
		return r
	end
	cleanup(char)
	if weaponId == nil or weaponId == "" or not Weapons.get(weaponId) then
		return nil
	end
	local rig = GunRig.new(weaponId, folder)
	local waist = char:FindFirstChild("UpperTorso") and char.UpperTorso:FindFirstChild("Waist")
	local neck = char:FindFirstChild("Head") and char.Head:FindFirstChild("Neck")
	r = {
		Rig = rig,
		Id = weaponId,
		W = Weapons.get(weaponId),
		IK = {},
		Waist = waist,
		Neck = neck,
		Lean = 0,
		Eye = rig:Attachment("ADS_Eye").Position,
		Pitch = 0,
	}
	r.IK.Right = makeIK(char, "Right", rig:Attachment("RightGrip"))
	r.IK.Left = makeIK(char, "Left", rig:Attachment("LeftGrip"))
	Fx.prepareMuzzle(rig:Attachment("Muzzle"))
	rigs[char] = r
	return r
end

local function update(dt: number)
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		if char and (p ~= player or State.DebugView) then
			local hum = char:FindFirstChildOfClass("Humanoid")
			local head = char:FindFirstChild("Head")
			local root = char:FindFirstChild("HumanoidRootPart")
			local alive = hum and hum.Health > 0 and head and root
			local weaponId = char:GetAttribute("Weapon")
			if not alive or char:GetAttribute("Downed") or char:GetAttribute("Mounted") then
				weaponId = nil
			end
			local r = ensure(char, weaponId)
			if r then
				local target, leanTarget = AimNet.get(p)
				if not Stances.canLean(char:GetAttribute("Stance")) then
					leanTarget = 0
				end
				r.Pitch += (target - r.Pitch) * math.min(1, dt * 12)
				r.Lean += (leanTarget - r.Lean) * math.min(1, dt * 10)
				local pitch, roll = r.Pitch, -r.Lean * Stances.LEAN_ANGLE
				-- aim bend (and prone: chest up, head up looking forward)
				local waistBend, neckBend = Stances.upperBend(char:GetAttribute("Stance"), pitch)
				if r.Waist then
					Stances.poseJoint(r.Waist, function(base)
						return base * CFrame.Angles(waistBend, 0, roll)
					end)
				end
				if r.Neck then
					Stances.poseJoint(r.Neck, function(base)
						return base * CFrame.Angles(neckBend, 0, 0)
					end)
				end
				local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
				if flat.Magnitude < 0.01 then
					flat = Vector3.new(0, 0, -1)
				end
				local eye = head.Position + Vector3.new(0, 0.15, 0)
				local aimCF = CFrame.lookAt(eye, eye + flat) * CFrame.Angles(pitch, 0, 0)
				local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
				local gunCF
				local prone = char:GetAttribute("Stance") == "Prone"
				if prone then
					-- lying: stock tucked in, rifle just under the cheek so the hands stay off the ground
					gunCF = aimCF * CFrame.new(0.3, -0.08, 0) * CFrame.new(-r.Eye)
				elseif r.W.Class == "Pistol" then
					gunCF = aimCF * CFrame.new(0.15, -0.35, 0) * CFrame.new(-r.Eye) * CFrame.new(0, 0, -0.1)
				else
					gunCF = aimCF * CFrame.new(0.42, -0.3, 0) * CFrame.new(-r.Eye)
				end
				if speed > Config.Movement.Walk + 2 and not prone then -- sprinting: carry the gun lowered
					gunCF = CFrame.new(eye) * CFrame.lookAt(Vector3.zero, flat) * CFrame.new(0.2, -1.1, -0.4)
						* CFrame.Angles(-0.6, 0.7, 0.2) * CFrame.new(-r.Eye * Vector3.new(0, 0, 0.3))
				end
				r.Rig:Render(gunCF)
			end
		end
	end
	for char in pairs(rigs) do
		if not char.Parent then
			cleanup(char)
		end
	end
end

-- muzzle attachment for a shooter (character gun or manned emplacement)
local function muzzleFor(shooter: Player, w): Attachment?
	local char = shooter.Character
	if char and char:GetAttribute("Mounted") then
		local emps = workspace:FindFirstChild("Gunplay") and workspace.Gunplay:FindFirstChild("Emplacements")
		local emp = emps and emps:FindFirstChild(char:GetAttribute("Mounted"))
		if emp and emp:FindFirstChild("Gun") then
			return emp.Gun.Handle:FindFirstChild("Muzzle")
		end
	end
	local r = char and rigs[char]
	if not r then
		return nil
	end
	-- a launcher shot leaves from its own muzzle (FE1112 tube)
	return (w and w.Muzzle and r.Rig:Attachment(w.Muzzle)) or r.Rig:Attachment("Muzzle")
end

-- muzzle flash (if we have the gun) and the report: near and sharp, or far,
-- delayed by the speed of sound and muffled
local function playReport(shooter: Player, w, origin: Vector3, muzzle: Attachment?)
	local src = muzzle and muzzle.WorldPosition or origin
	if muzzle then
		Fx.muzzle(muzzle, w.Suppressed, w.Class == "Pistol" and 0.6 or 1)
	end
	local dist = (camera.CFrame.Position - src).Magnitude
	local def = Sounds.Shot[w.Sound]
	if dist < 250 or w.Suppressed then
		Sounds.play3D(def, muzzle or src, { Min = 15, Max = w.Suppressed and 160 or 900, Volume = 1.1 })
	else
		local delay = dist / Config.SpeedOfSound
		task.delay(delay, function()
			Sounds.play3D(def, src, { Min = 60, Max = 4000, Volume = 0.9, Muffle = true, Speed = 0.9 })
		end)
	end
end

local function onShot(shooter: Player, weaponId: string, origin: Vector3, dir: Vector3, shotId: number)
	local w = Weapons.get(weaponId)
	if not w or typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then
		return
	end
	local muzzle = muzzleFor(shooter, w)
	local ignore = {}
	if shooter.Character then
		table.insert(ignore, shooter.Character)
	end
	if w.Pellets then
		-- same seeded pattern the shooter and the server used
		for _, d in ipairs(Ballistics.pellets(dir.Unit, w.Pellets, math.rad(w.PelletSpread), shotId)) do
			Projectiles.fire(origin, d, w.Caliber, { Shooter = shooter, Ignore = ignore })
		end
	else
		local tracer = ShotNet.isTracer(w, shotId)
		Projectiles.fire(origin, dir, w.Caliber, { Shooter = shooter, Tracer = tracer, Ignore = ignore })
	end
	playReport(shooter, w, origin, muzzle)
end

-- batched distant reports: { {shooter, weaponId, origin}, ... }
local function onReports(list)
	if typeof(list) ~= "table" then
		return
	end
	for _, e in ipairs(list) do
		local shooter, weaponId, origin = e[1], e[2], e[3]
		local w = typeof(weaponId) == "string" and Weapons.get(weaponId)
		if w and typeof(origin) == "Vector3" and typeof(shooter) == "Instance" and shooter:IsA("Player") then
			local muzzle = muzzleFor(shooter, w)
			if muzzle and (camera.CFrame.Position - origin).Magnitude > ShotNet.FLASH_RANGE then
				muzzle = nil -- too far to see the flash
			end
			playReport(shooter, w, origin, muzzle)
		end
	end
end

function ThirdPerson.init()
	AimNet.listen()
	RunService:BindToRenderStep("GunplayThirdPerson", Enum.RenderPriority.Character.Value + 1, update)
	Remotes.ShotFx.OnClientEvent:Connect(onShot)
	Remotes.ShotReport.OnClientEvent:Connect(onReports)
end

return ThirdPerson
