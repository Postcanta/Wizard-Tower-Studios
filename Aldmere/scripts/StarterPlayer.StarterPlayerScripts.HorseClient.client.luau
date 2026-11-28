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
--    In the air (the ground further below than the horse stands) the legs blend into a jump tuck (JUMP_POSE) and the
--    body pitches nose-up while rising, nose-down while falling.
--  * Sound, for every horse: hooves (a looped trot or gallop, sped up with ground speed) for the HOOF_VOICES nearest
--    moving horses; a neigh when one rears or dies; now and then a snort or a neigh; a thud on landing a jump.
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
-- jump tuck, per joint (by the name of the part it moves): rotation about X in degrees; + swings a leg forward.
-- The template's lower front legs are named crossed over (RFLeg1 -> LFLeg2).
local JUMP_POSE = {
	RFLeg1 = 65, LFleg1 = 65, -- front legs reach forward
	LFLeg2 = -95, RFLeg2 = -95, -- and fold at the knee
	LBLEG1 = -35, RBLeg1 = -35, -- hind legs trail back
	BLLeg2 = -15, BRLeg2 = -15,
	BLLeg3 = 20, BRLeg3 = 20,
}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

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
	hum: Humanoid?,
	joints: { [Motor6D]: number }, -- JUMP_POSE angle per leg joint
	airK: number, -- 0 on the ground, 1 in the jump pose
	airT: number?, -- when it left the ground
	hoof: { [string]: Sound },
	rearSeen: number,
	deadSeen: boolean,
	nextCall: number,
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
		local joints = {}
		for _, m in model:GetDescendants() do
			if m:IsA("Motor6D") and m.Part1 and JUMP_POSE[m.Part1.Name] then
				joints[m] = math.rad(JUMP_POSE[m.Part1.Name])
			end
		end
		rigs[model :: Model] = {
			model = model :: Model,
			root = root,
			rootMotor = root:FindFirstChildOfClass("Motor6D"),
			animator = animator,
			tracks = {},
			gait = nil,
			hum = if hum and hum:IsA("Humanoid") then hum else nil,
			joints = joints,
			airK = 0,
			airT = nil,
			hoof = {},
			rearSeen = model:GetAttribute("RearT") or 0,
			deadSeen = model:GetAttribute("CState") == "Dead",
			nextCall = os.clock() + math.random() * 10,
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

-- Sound -------------------------------------------------------------------------
-- All through SoundService.Combat (made by CombatClient), so COMBAT_VOLUME covers horses too.
-- Sounds: free Creator Store uploads (hooves, neighs, snort) and Pro Sound Effects (landing); see CREDITS.md.
local SoundService = game:GetService("SoundService")
local HOOVES = {
	Trot = { id = "rbxassetid://92630369612488", ref = 14, volume = 0.3 }, -- walk and trot
	Gallop = { id = "rbxassetid://118636555040923", ref = 38, volume = 0.45 }, -- canter and gallop
}
local NEIGH = {
	"rbxassetid://86618141775037", "rbxassetid://117237268224853", "rbxassetid://101661366699612",
	"rbxassetid://609578817", "rbxassetid://609583077",
}
local SNORT = { "rbxassetid://85390195275858" }
local LAND = { "rbxassetid://9113510182" }
local HOOF_VOICES = 8 -- only the nearest moving horses get hooves
local HOOF_RANGE = 90
local CALL_RANGE = 120
local lastIdleCall = 0 -- idle snorts and neighs, all horses together: at most one every 2.5 s

task.spawn(function()
	local list: { Instance } = {} -- Sound instances: bare id strings would be fetched as images
	for _, pool in { { HOOVES.Trot.id, HOOVES.Gallop.id }, NEIGH, SNORT, LAND } do
		for _, id in pool do
			local s = Instance.new("Sound")
			s.SoundId = id
			table.insert(list, s)
		end
	end
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync(list)
	end)
end)

local function call(root: BasePart, pool: { string }, pitch: number, volume: number, range: number)
	local s = Instance.new("Sound")
	s.SoundId = pool[math.random(1, #pool)]
	s.Volume = volume
	s.PlaybackSpeed = pitch * (0.94 + math.random() * 0.12)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 10
	s.RollOffMaxDistance = range
	s.SoundGroup = SoundService:FindFirstChild("Combat") :: SoundGroup?
	s.Parent = root
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay(5, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function hoofSound(r: Rig, gait: string): Sound
	local s = r.hoof[gait]
	if s then
		return s
	end
	local snd = Instance.new("Sound")
	snd.Name = "Hooves" .. gait
	snd.SoundId = HOOVES[gait].id
	snd.Looped = true
	snd.Volume = 0
	snd.RollOffMode = Enum.RollOffMode.InverseTapered
	snd.RollOffMinDistance = 8
	snd.RollOffMaxDistance = HOOF_RANGE + 20
	snd.SoundGroup = SoundService:FindFirstChild("Combat") :: SoundGroup?
	snd.Parent = r.root
	r.hoof[gait] = snd
	return snd
end

local function silence(r: Rig)
	for _, snd in r.hoof do
		snd.Volume = 0
		if snd.Playing then
			snd:Stop()
		end
	end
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

RunService.PreSimulation:Connect(function(dt)
	local now = workspace:GetServerTimeNow()
	local clock = os.clock()
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero

	-- which horses get hooves: the nearest moving ones
	local moving = {}
	for model, r in rigs do
		local d = (r.root.Position - camPos).Magnitude
		local v = r.root.AssemblyLinearVelocity
		if model.Parent and d < HOOF_RANGE and Vector3.new(v.X, 0, v.Z).Magnitude > 0.8 and model:GetAttribute("CState") ~= "Dead" then
			table.insert(moving, { model = model, d = d })
		end
	end
	table.sort(moving, function(a, b)
		return a.d < b.d
	end)
	local hoofSet: { [Model]: boolean } = {}
	for i = 1, math.min(HOOF_VOICES, #moving) do
		hoofSet[moving[i].model] = true
	end

	for model, r in rigs do
		if not model.Parent then
			rigs[model] = nil
			continue
		end
		local dist = (r.root.Position - camPos).Magnitude
		if cam and dist > 300 then
			silence(r)
			continue
		end
		local v = r.root.AssemblyLinearVelocity
		local s = Vector3.new(v.X, 0, v.Z).Magnitude
		local dead = model:GetAttribute("CState") == "Dead"

		-- airborne: the ground further below than the horse stands
		local air = false
		if not dead and r.hum then
			rayParams.FilterDescendantsInstances = { model }
			local hit = workspace:Raycast(r.root.Position, Vector3.new(0, -16, 0), rayParams)
			local stand = (r.hum :: Humanoid).HipHeight + r.root.Size.Y / 2
			air = hit == nil or hit.Distance > stand + 1.5
		end
		if air then
			r.airT = r.airT or clock
		elseif r.airT then
			if clock - r.airT > 0.35 and dist < CALL_RANGE then
				call(r.root, LAND, 0.6, 0.5, 70)
			end
			r.airT = nil
		end
		r.airK = math.clamp(r.airK + (if air then dt else -dt) / 0.12, 0, 1)

		-- hooves
		for gait, def in HOOVES do
			local want = 0
			if hoofSet[model] and not air and (if s < 20 then "Trot" else "Gallop") == gait then
				want = def.volume * math.clamp(s / def.ref, 0.35, 1)
			end
			local snd = r.hoof[gait]
			if want > 0 or snd then
				snd = hoofSound(r, gait)
				snd.Volume += (want - snd.Volume) * math.min(1, dt * 6)
				if want > 0 then
					snd.PlaybackSpeed = math.clamp(s / def.ref, 0.6, 1.3)
					if not snd.Playing then
						snd.TimePosition = math.random() * 2
						snd:Play()
					end
				elseif snd.Volume < 0.01 and snd.Playing then
					snd:Stop()
				end
			end
		end

		-- calls: rearing and dying neigh; standing near the camera it snorts now and then, galloping it may neigh
		local rearT = model:GetAttribute("RearT") or 0
		if rearT ~= r.rearSeen then
			r.rearSeen = rearT
			if not dead and dist < CALL_RANGE then
				call(r.root, NEIGH, 1, 0.6, CALL_RANGE)
			end
		end
		if dead and not r.deadSeen then
			r.deadSeen = true
			if dist < CALL_RANGE then
				call(r.root, NEIGH, 0.8, 0.7, CALL_RANGE)
			end
		end
		if not dead and clock > r.nextCall then
			r.nextCall = clock + 8 + math.random() * 16
			if clock - lastIdleCall > 2.5 then
				if dist < 40 and s < 3 then
					lastIdleCall = clock
					call(r.root, SNORT, 1, 0.4, 50)
				elseif dist < 70 and s > 20 and math.random() < 0.3 then
					lastIdleCall = clock
					call(r.root, NEIGH, 1.05, 0.35, 90)
				end
			end
		end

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

		-- jump tuck, blended over the gait pose
		if r.airK > 0 then
			for m, a in r.joints do
				m.Transform = m.Transform:Lerp(CFrame.Angles(a, 0, 0), r.airK)
			end
		end

		-- rearing / falling, on top of the animated pose (rotations about the hind legs, in the root's space)
		local M = r.rootMotor
		if M then
			local deadK = if dead then math.clamp((now - (model:GetAttribute("CStateT") or now)) / 0.7, 0, 1) else 0
			local rear = if dead then 0 else envelope(now - (model:GetAttribute("RearT") or -100), Config.Horse.RearTime, 0.35, 0.45)
			local pitch = r.airK * math.clamp(v.Y / 30, -0.6, 1) * math.rad(14) -- nose up rising, down falling
			if rear > 0 or deadK > 0 or pitch ~= 0 then
				local tilt = CFrame.Angles(math.rad(38) * rear + pitch, 0, math.rad(85) * deadK)
				local w = CFrame.new(0, -2.6 * deadK, 0) * REAR_PIVOT * tilt * REAR_PIVOT:Inverse()
				local base = if dead then CFrame.identity else M.Transform
				M.Transform = M.C0:Inverse() * w * M.C0 * base
			end
		end
	end
end)
