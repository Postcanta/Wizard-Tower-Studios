--!strict
-- Horses on the client.
--  * Riding: while the local character sits on a horse (an ObjectValue "Mount" in the character points at it), this
--    client owns the horse's physics and steers it with HorseMotor. Input is the character's MoveDirection taken
--    relative to the camera: forward/back = throttle, left/right = turn (WASD, thumbstick or gamepad stick alike).
--    The rider's look direction goes to the server 10x a second (Remote "Aim") so attacks go where they look.
--    Jump (Space / gamepad A / the touch jump button) jumps the horse: while mounted the rider's own Jumping state is
--    switched off (so the seat can't throw them off) and their Jump press is passed to the horse instead.
--    A trample (horse attribute BumpT) takes speed off.
--  * Animation, for every horse (tag "Horse"): the template's own gaits (ReplicatedStorage.Aldmere.HorseClips:
--    Horse_idle/walk/trot/canter/gallop) picked and sped up by ground speed. On top of the Animator's pose, rearing
--    (attribute RearT) lifts the front about the hind legs and a dead horse (CState = Dead) rolls onto its side.
--    Published clip ids go in AnimIds (Horse_*); unpublished clips play in Studio only.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Config = require(Shared.Config)
local HorseMotor = require(Shared.HorseMotor)
local AnimIds = require(Shared:WaitForChild("AnimIds")) :: { [string]: number }
local Clips = Shared:WaitForChild("HorseClips")
local Remote: RemoteEvent = Shared.Remotes:WaitForChild("Combat")

local player = Players.LocalPlayer

-- Riding ------------------------------------------------------------------------

local riding: Model? = nil
local motor: HorseMotor.State? = nil
local lastAim = 0
local lastJump = 0
local lastBump = 0
local jumpConn: RBXScriptConnection? = nil
local riderHum: Humanoid? = nil

local function rearing(model: Model): boolean
	local t = model:GetAttribute("RearT")
	return t ~= nil and workspace:GetServerTimeNow() - t < Config.Horse.RearTime
end

local function horseJump(horse: Model)
	local hh = horse:FindFirstChildOfClass("Humanoid")
	if not hh or hh.FloorMaterial == Enum.Material.Air or os.clock() - lastJump < Config.Horse.JumpCooldown then
		return
	end
	if horse:GetAttribute("CState") == "Dead" or rearing(horse) then
		return
	end
	lastJump = os.clock()
	hh.UseJumpPower = true
	hh.JumpPower = Config.Horse.JumpPower
	hh.Jump = true
end

-- Mounted: the rider can't jump out of the seat; their jump press jumps the horse.
local function hookJump(hum: Humanoid)
	if jumpConn then
		jumpConn:Disconnect()
	end
	riderHum = hum
	hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	jumpConn = hum:GetPropertyChangedSignal("Jump"):Connect(function()
		if hum.Jump and riding and hum.SeatPart then
			hum.Jump = false
			horseJump(riding :: Model)
		end
	end)
end

local function unhookJump()
	if jumpConn then
		jumpConn:Disconnect()
		jumpConn = nil
	end
	if riderHum then
		riderHum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		riderHum = nil
	end
end

RunService.PreSimulation:Connect(function(dt)
	local char = player.Character
	local link = char and char:FindFirstChild("Mount") :: ObjectValue?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local horse = link and link.Value :: Model?
	if not (horse and hum and hum.SeatPart and horse.Parent and horse.PrimaryPart) then
		local was = riding
		riding, motor = nil, nil
		unhookJump()
		-- just left the saddle (F, or the horse fell): step down on the horse's left instead of standing on it.
		-- The character belongs to this client, so the server can't place it.
		if was and was.PrimaryPart and char and hum and hum.Health > 0 and not hum.SeatPart then
			local root = was.PrimaryPart :: BasePart
			local r = root.CFrame
			char:PivotTo(CFrame.new((r * CFrame.new(-3.4, -root.Size.Y / 2 + 3, 0)).Position) * r.Rotation)
		end
		return
	end
	if riding ~= horse or not motor then
		riding = horse
		motor = HorseMotor.New(horse)
		lastBump = horse:GetAttribute("BumpT") or 0
		hookJump(hum)
	end
	local m = motor :: HorseMotor.State
	local bump = horse:GetAttribute("BumpT") or 0
	if bump ~= lastBump then
		lastBump = bump
		m.speed *= Config.Horse.TrampleSlow
	end
	local cam = workspace.CurrentCamera
	local f = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
	f = if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
	local right = Vector3.new(-f.Z, 0, f.X)
	local move = hum.MoveDirection
	local throttle = math.clamp(move:Dot(f), -1, 1)
	local steer = math.clamp(move:Dot(right), -1, 1)
	local dead = horse:GetAttribute("CState") == "Dead"
	HorseMotor.Step(m, throttle, steer, dt, dead or rearing(horse))
	if not dead then
		HorseMotor.Apply(horse, m)
	end
	local t = os.clock()
	if t - lastAim >= Config.Horse.AimSendInterval then
		lastAim = t
		Remote:FireServer("Aim", f)
	end
end)

-- Animation ---------------------------------------------------------------------

-- gait clip, top speed for that gait, the speed the clip looks right at (playback scales by speed / that)
local GAITS = {
	{ "Horse_idle", 0.8, 0 },
	{ "Horse_walk", 9, 6 },
	{ "Horse_trot", 20, 14 },
	{ "Horse_canter", 32, 24 },
	{ "Horse_gallop", math.huge, 38 },
}
local REAR_PIVOT = CFrame.new(0, -0.5, 3.2) -- about the hind legs, in the root's space
local FADE = 0.3

local animations: { [string]: Animation | false } = {}
local function animationFor(name: string): Animation?
	local cached = animations[name]
	if cached ~= nil then
		return cached or nil
	end
	local id = AnimIds[name]
	local content: string? = nil
	if id and id ~= 0 then
		content = "rbxassetid://" .. id
	elseif RunService:IsStudio() then
		local seq = Clips:FindFirstChild(name)
		if seq then
			local ok, res = pcall(function()
				return (game:GetService("KeyframeSequenceProvider") :: any):RegisterKeyframeSequence(seq)
			end)
			if ok then
				content = tostring(res)
			end
		end
	end
	if not content then
		animations[name] = false
		return nil
	end
	local a = Instance.new("Animation")
	a.Name = name
	a.AnimationId = content
	animations[name] = a
	return a
end

type Rig = {
	model: Model,
	root: BasePart,
	rootMotor: Motor6D?,
	animator: Animator?,
	tracks: { [string]: AnimationTrack },
	gait: string?,
}
local rigs: { [Model]: Rig } = {}

local function track(model: Instance)
	if not model:IsA("Model") or rigs[model] then
		return
	end
	task.spawn(function()
		local root = model:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		local hum = model:WaitForChild("Humanoid", 10)
		local animator = hum and hum:WaitForChild("Animator", 10) :: Animator?
		if not root then
			return
		end
		rigs[model :: Model] = {
			model = model :: Model,
			root = root,
			rootMotor = root:FindFirstChildOfClass("Motor6D"),
			animator = animator,
			tracks = {},
			gait = nil,
		}
	end)
end
CollectionService:GetInstanceAddedSignal("Horse"):Connect(track)
CollectionService:GetInstanceRemovedSignal("Horse"):Connect(function(m)
	rigs[m :: Model] = nil
end)
for _, m in CollectionService:GetTagged("Horse") do
	track(m)
end

local function getTrack(r: Rig, name: string): AnimationTrack?
	local t = r.tracks[name]
	if t then
		return t
	end
	local anim = r.animator and animationFor(name)
	if not anim then
		return nil
	end
	t = (r.animator :: Animator):LoadAnimation(anim)
	t.Looped = true
	r.tracks[name] = t
	return t
end

-- 0 -> 1 over `up` seconds, held, back to 0 over `down` seconds before `total`
local function envelope(t: number, total: number, up: number, down: number): number
	if t < 0 or t > total then
		return 0
	end
	if t < up then
		return math.sin(t / up * math.pi / 2)
	end
	if t > total - down then
		return math.max(0, (total - t) / down)
	end
	return 1
end

RunService.PreSimulation:Connect(function()
	local now = workspace:GetServerTimeNow()
	local cam = workspace.CurrentCamera
	for model, r in rigs do
		if not model.Parent then
			rigs[model] = nil
			continue
		end
		if cam and (r.root.Position - cam.CFrame.Position).Magnitude > 300 then
			continue
		end
		local v = r.root.AssemblyLinearVelocity
		local s = Vector3.new(v.X, 0, v.Z).Magnitude
		local dead = model:GetAttribute("CState") == "Dead"

		-- gait
		if dead then
			if r.gait then
				for _, t in r.tracks do
					t:Stop(FADE)
				end
				r.gait = nil
			end
		else
			local want, ref = GAITS[1][1], 0
			for _, g in GAITS do
				if s < g[2] then
					want, ref = g[1], g[3]
					break
				end
			end
			local t = getTrack(r, want)
			if t then
				if r.gait ~= want then
					local old = r.gait and r.tracks[r.gait]
					if old then
						old:Stop(FADE)
					end
					t:Play(FADE)
					r.gait = want
				end
				t:AdjustSpeed(if ref > 0 then math.clamp(s / ref, 0.5, 1.6) else 1)
			end
		end

		-- rearing / falling, on top of the animated pose (rotations about the hind legs, in the root's space)
		local M = r.rootMotor
		if M then
			local deadK = if dead then math.clamp((now - (model:GetAttribute("CStateT") or now)) / 0.7, 0, 1) else 0
			local rear = if dead then 0 else envelope(now - (model:GetAttribute("RearT") or -100), Config.Horse.RearTime, 0.35, 0.45)
			if rear > 0 or deadK > 0 then
				local tilt = CFrame.Angles(math.rad(38) * rear, 0, math.rad(85) * deadK)
				local w = CFrame.new(0, -2.6 * deadK, 0) * REAR_PIVOT * tilt * REAR_PIVOT:Inverse()
				local base = if dead then CFrame.identity else M.Transform
				M.Transform = M.C0:Inverse() * w * M.C0 * base
			end
		end
	end
end)
