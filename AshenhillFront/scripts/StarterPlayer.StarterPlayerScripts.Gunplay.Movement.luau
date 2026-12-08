--[[
	Movement (client): first-person camera lock, walk / sprint / crouch, stamina,
	hold breath, jump cost, downed posture, and aim-pitch replication.

	Sprint action (Shift / LS) = sprint, or hold breath while aiming. On a gamepad a
	click of LS toggles sprint until you stop moving or aim.
	Crouch action (C) toggles crouch; Prone action (Z) toggles prone. On a gamepad,
	tap B = crouch, hold B = prone. Keys live in Controls.
	Prone: slow crawl, no sprint or jump, camera at the lying head, and a short
	transition you can't shoot through (State.StanceBusyUntil).
	Lean (hold Q / E, or hold LB and push the left stick): standing or crouched,
	not while sprinting, mounted or on the bipod. Clamped so the head stays out
	of walls; the camera shifts and rolls. State.Lean (-1..1) goes to the server
	with our aim (AimNet), which leans our hitboxes and shows others the lean.

	Inertia (Config.Inertia, Tarkov-style): the body has momentum. Roblox's
	PlayerModule movement is switched off (ControlModule.Enabled = false); each frame,
	just before physics, we read WASD / left stick (Controls.moveVector) and move the
	Humanoid with a smoothed velocity that accelerates / decelerates at limited rates
	(slower with heavier weapons and low stamina, nearly none in the air). Jump is
	Space / A (Controls.jumpHeld). With Config.Inertia.Enabled = false the
	PlayerModule is left on and moves you as before. Lean is a critically damped
	spring, so it builds up and settles instead of snapping.

	Stance is owned by the server (server Stance module). A change here is a
	prediction: it applies at once and asks the server; a refusal (e.g. no room to
	stand up) snaps it back, and stances the server forces (downed, mounted) are
	followed through the char's "Stance" attribute.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Stances = require(Gunplay.Stances)
local AimNet = require(Gunplay.AimNet)
local Remotes = Gunplay.Remotes

local State = require(script.Parent.State)
local Controls = require(script.Parent.Controls)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local Movement = {}

local shiftHeld = false -- Sprint action held (either device)
local padSprint = false -- gamepad LS click toggles sprint on
local defaultHip = nil
local lastStaminaUse = 0
local lastLook = 0
local pendingStance, pendingAt = nil, 0 -- predicted stance the server hasn't confirmed yet
local blockedUntil = 0 -- after a refusal ("no room..."), don't retry at once (sprint would spam)
local padHoldAt = nil -- gamepad B pressed at (tap = crouch, hold = prone)
local stanceCam = Vector3.zero -- eased stance camera offset (CameraOffset = this + lean + bipod shift)
local leanLeftHeld, leanRightHeld, padLeanHeld = false, false, false
local leanParams = RaycastParams.new()
leanParams.FilterType = Enum.RaycastFilterType.Exclude
leanParams.IgnoreWater = true
local PAD_HOLD = 0.35
local stanceConn = nil
local PENDING_TIMEOUT = 1.5
local breathExhaustedUntil = 0
local leanVel = 0 -- lean spring velocity (units/s)
local vel = Vector3.zero -- inertia: our smoothed horizontal velocity (studs/s)
local topSpeed = 0 -- this frame's allowed speed (stance / sprint / aim / weapon)
local hardStop = false -- downed, mounted, bipod, menu: no sliding
local lastRootPos = nil -- for measuring our real ground speed (AssemblyLinearVelocity reads 0 here)
-- input and view direction, sampled every render frame: UserInputService and the
-- camera can't be used inside simulation callbacks, so applyInertia reads these
local inputMove = Vector2.zero
local inputJump = false
local viewFlat = Vector3.new(0, 0, -1)

local function humanoid(): Humanoid?
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local SP = game:GetService("StarterPlayer")

function Movement.setFirstPerson(on: boolean)
	if on and State.DebugView then
		-- Studio debug view: camera behind your own body (mouse still turns it)
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMinZoomDistance = 9
		player.CameraMaxZoomDistance = 9
		UIS.MouseIconEnabled = false
	elseif on then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		player.CameraMinZoomDistance = SP.CameraMinZoomDistance
		player.CameraMaxZoomDistance = SP.CameraMaxZoomDistance
		UIS.MouseIconEnabled = false
	else
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMinZoomDistance = SP.CameraMinZoomDistance
		player.CameraMaxZoomDistance = SP.CameraMaxZoomDistance
		UIS.MouseIconEnabled = true
	end
end

function Movement.onSpawn(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	defaultHip = hum.HipHeight
	State.Stamina = Config.Stamina.Max
	State.Crouching = false
	State.Prone = false
	State.Stance = "Stand"
	State.StanceBusyUntil = 0
	hum.CameraOffset = Vector3.zero
	stanceCam = Vector3.zero
	State.BipodShift = 0
	State.Lean = 0
	State.LeanVel = 0
	State.LeanRoll = 0
	leanVel = 0
	vel = Vector3.zero
	State.Sprinting = false
	State.Breath = 1
	pendingStance = nil
	padHoldAt = nil
	if stanceConn then
		stanceConn:Disconnect()
	end
	-- follow the server's stance unless we're waiting on our own request
	stanceConn = char:GetAttributeChangedSignal("Stance"):Connect(function()
		local s = char:GetAttribute("Stance")
		if pendingStance == nil or s == pendingStance then
			pendingStance = nil
			Movement.applyStance(s)
		end
	end)
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			State.Stamina = math.max(0, State.Stamina - Config.Stamina.JumpCost)
			lastStaminaUse = os.clock()
		elseif new == Enum.HumanoidStateType.Landed then
			-- landing eats your momentum (and WeaponController dips the gun)
			vel *= Config.Inertia.LandingKeep
			State.LandedAt = os.clock()
		end
	end)
end

-- local state from a stance name (prediction or server value)
function Movement.applyStance(name: string?)
	name = (name and Stances.List[name]) and name or "Stand"
	local from = State.Stance or "Stand"
	if from == name then
		return
	end
	-- pose our own body at once (the server does the same for everyone); if the
	-- body can't be laid down, don't go prone: lowering it standing would fling it
	local char = player.Character
	if char and not Stances.applyPose(char, name) and name == "Prone" then
		return
	end
	State.Stance = name
	State.Crouching = name == "Crouch"
	State.Prone = name == "Prone"
	local t = Stances.transition(from, name)
	if t > 0 then
		State.StanceBusyUntil = os.clock() + t
	end
	State.emit("StanceChanged")
end

local function setStance(want: string)
	if State.Stance == want then
		return
	end
	local now = os.clock()
	if now < blockedUntil then
		return
	end
	if pendingStance and now - pendingAt < Stances.MinInterval then
		return -- the server would refuse a change this soon anyway
	end
	Movement.applyStance(want) -- predict
	pendingStance, pendingAt = want, now
	Remotes.Stance:FireServer(want)
end

local function toggleCrouch()
	setStance(State.Stance == "Crouch" and "Stand" or "Crouch")
end

local function toggleProne()
	setStance(State.Stance == "Prone" and "Stand" or "Prone")
end

local function onServerStance(actual: string, reason: string?)
	-- the server refused our request: take its stance
	pendingStance = nil
	Movement.applyStance(actual)
	if reason then
		blockedUntil = os.clock() + 1
		State.emit("Notify", reason)
	end
end

local function onSprint(begin: boolean, input: InputObject): boolean?
	shiftHeld = begin
	if begin and input.KeyCode == Enum.KeyCode.ButtonL3 and not State.Aiming then
		padSprint = not padSprint
	end
	return true
end

local function onFoot(): boolean
	return not State.MenuOpen and not State.Downed and not State.Mounted
end

local function onCrouch(begin: boolean, input: InputObject): boolean?
	if input.KeyCode == Enum.KeyCode.ButtonB then
		-- gamepad: tap = crouch, hold = prone (the hold fires from update)
		if not begin then
			if padHoldAt then
				padHoldAt = nil
				toggleCrouch()
			end
			return false
		end
		if not onFoot() then
			return false -- B passes on to Leave / GiveUp
		end
		padHoldAt = os.clock()
		padSprint = false
		return true
	end
	if not begin or not onFoot() then
		return false
	end
	toggleCrouch()
	padSprint = false
	return true
end

local function leanKey(side: number)
	return function(begin: boolean): boolean?
		if side < 0 then
			leanLeftHeld = begin
		else
			leanRightHeld = begin
		end
		return begin and onFoot()
	end
end

local function onLeanMode(begin: boolean): boolean?
	padLeanHeld = begin
	return begin and onFoot()
end

-- 0..1: how far we may lean toward `side` before the head meets a wall
local function leanRoomToward(side: number, root: BasePart): number
	local ignore = { camera }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local guns = workspace:FindFirstChild("GunplayWorldGuns")
	if guns then
		table.insert(ignore, guns)
	end
	leanParams.FilterDescendantsInstances = ignore
	local eye = root.CFrame * (stanceCam + Vector3.new(0, 1.5, 0))
	local dir = root.CFrame.RightVector * side
	local reach = Stances.LEAN_SHIFT + Stances.HEAD_CLEARANCE
	local nearest = reach
	for _, dy in ipairs({ 0, -0.7 }) do -- head and shoulder height
		local hit = workspace:Raycast(eye + Vector3.new(0, dy, 0), dir * reach, leanParams)
		if hit and hit.Instance.CanCollide then
			nearest = math.min(nearest, hit.Distance)
		end
	end
	return Stances.leanRoom(nearest)
end

local function onProne(begin: boolean): boolean?
	if not begin or not onFoot() then
		return false
	end
	toggleProne()
	padSprint = false
	return true
end

local function weaponSpeedMult(): number
	local char = player.Character
	local id = char and char:GetAttribute("Weapon")
	local w = id and id ~= "" and Weapons.get(id)
	return (w and w.SpeedMult) or 1
end

local function weaponWeight(): number
	local char = player.Character
	local id = char and char:GetAttribute("Weapon")
	local w = id and id ~= "" and Weapons.get(id)
	return (w and w.Weight) or 1
end

-- Roblox's PlayerModule (StarterPlayer.PlayerModule) exposes ControlModule.Enabled;
-- turning it off stops its Humanoid:Move / Jump calls so ours are the only ones.
local function setRobloxControls(on: boolean): boolean
	local pm = SP:FindFirstChild("PlayerModule")
	if not pm then
		return false
	end
	local ok, err = pcall(function()
		(require(pm :: any) :: any).ControlModule.Enabled = on
	end)
	if not ok then
		warn("[Movement] couldn't switch PlayerModule controls:", err)
	end
	return ok
end

-- Runs every frame on PreRender. StarterPlayer.DevComputerMovementMode and
-- DevTouchMovementMode are Scriptable, so the PlayerModule never moves the
-- character and these Move / WalkSpeed / Jump writes are the only ones.
local function applyInertia(dt: number)
	dt = (type(dt) == "number" and dt > 0) and dt or 1 / 60
	local I = Config.Inertia
	if not I.Enabled then
		return
	end
	local hum = humanoid()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.Health <= 0 then
		vel = Vector3.zero
		lastRootPos = nil
		State.MoveVel = Vector3.zero
		return
	end
	-- real horizontal speed over the last frame, from position
	local pos = root.Position
	local actual = nil
	if lastRootPos and dt > 0 then
		actual = ((pos - lastRootPos) * Vector3.new(1, 0, 1)) / dt
	end
	lastRootPos = pos
	if hardStop then
		vel = Vector3.zero
		State.MoveVel = vel
		hum.WalkSpeed = 0
		hum:Move(Vector3.zero, false)
		hum.Jump = false
		return
	end
	-- jump (JumpHeight is 0 when a jump isn't allowed: stamina, crouch, prone)
	if inputJump then
		hum.Jump = true
	end
	dt = math.min(dt, 0.1)

	-- wanted velocity: the raw stick / WASD vector, made camera-relative on the ground plane
	local mv = Vector3.new(inputMove.X, 0, -inputMove.Y)
	local yaw = CFrame.lookAt(Vector3.zero, viewFlat)
	local wish = yaw:VectorToWorldSpace(Vector3.new(mv.X, 0, mv.Z))
	if wish.Magnitude > 1 then
		wish = wish.Unit
	end
	local target = wish * topSpeed

	-- how fast we may change velocity this frame
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	local k = 1 / (math.max(weaponWeight(), 0.5) ^ I.WeightExponent)
	k *= 1 - (1 - I.LowStaminaMult) * (1 - math.clamp(State.Stamina / Config.Stamina.Max, 0, 1))
	local rate
	if not grounded then
		rate = I.AirAccel
	elseif target.Magnitude > vel.Magnitude + 0.01 then
		local walkTop = Config.Movement.Walk * weaponSpeedMult()
		rate = (State.Sprinting and vel.Magnitude > walkTop * 0.9) and I.SprintAccel or I.Accel
	else
		rate = I.Decel
	end
	local d = target - vel
	local maxStep = rate * k * dt
	if d.Magnitude > maxStep then
		d = d.Unit * maxStep
	end
	vel += d

	-- don't bank speed while pushing into a wall
	-- (only when clearly stuck; a big jump in position, e.g. a respawn, is ignored)
	if grounded and actual and actual.Magnitude < 60 then
		local cap = actual.Magnitude + 4
		if vel.Magnitude > cap then
			vel = vel.Unit * cap
		end
	end
	if target.Magnitude == 0 and vel.Magnitude < 0.05 then
		vel = Vector3.zero
	end

	State.MoveVel = vel -- WeaponController uses it for the gun's movement drift
	-- Humanoid:Move normalizes its vector, so the speed goes in WalkSpeed
	local speed = vel.Magnitude
	if speed > 1e-3 then
		hum.WalkSpeed = speed
		hum:Move(vel / speed, false)
	else
		hum.WalkSpeed = 0
		hum:Move(Vector3.zero, false)
	end
end

local function update(dt: number)
	local hum = humanoid()
	if not hum or hum.Health <= 0 then
		State.Sprinting = false
		State.Moving = false
		return
	end
	local char = player.Character
	local downed = char:GetAttribute("Downed") == true
	if downed ~= State.Downed then
		State.Downed = downed
		State.emit("DownedChanged", downed)
	end
	hum.PlatformStand = downed

	local moving = hum.MoveDirection.Magnitude > 0.1
	State.Moving = moving
	if State.DebugView and not State.MenuOpen and not State.Mounted then
		UIS.MouseBehavior = Enum.MouseBehavior.LockCenter -- turn the debug camera with the mouse
	end
	local S = Config.Stamina
	local now = os.clock()

	-- hold breath (shift while aiming)
	local wantBreath = shiftHeld and State.Aiming and now > breathExhaustedUntil
	if wantBreath and State.Breath > 0 then
		State.HoldingBreath = true
		State.Breath = math.max(0, State.Breath - dt / S.HoldBreathMax)
		if State.Breath <= 0 then
			breathExhaustedUntil = now + 2.5
			State.Stamina = math.max(0, State.Stamina - 25)
			lastStaminaUse = now
		end
	else
		State.HoldingBreath = false
		State.Breath = math.min(1, State.Breath + dt / (S.HoldBreathMax * 1.5))
	end

	-- sprint
	if padSprint and (not moving or State.Aiming or State.Stamina <= 0) then
		padSprint = false
	end
	if padHoldAt and now - padHoldAt >= PAD_HOLD then
		padHoldAt = nil
		if onFoot() then
			toggleProne()
		end
	end
	local canSprint = (shiftHeld or padSprint) and moving and not State.Aiming and not State.MenuOpen and not downed
		and not State.Mounted and not State.Prone and math.abs(State.Lean or 0) < 0.05
		and State.Stamina > (State.Sprinting and 0 or S.MinToSprint)
	if canSprint and State.Crouching then
		setStance("Stand")
	end
	if canSprint ~= State.Sprinting then
		State.Sprinting = canSprint
		State.emit("SprintChanged", canSprint)
	end
	if State.Sprinting then
		State.Stamina = math.max(0, State.Stamina - S.SprintDrain * dt)
		lastStaminaUse = now
	elseif now - lastStaminaUse > S.RegenDelay then
		State.Stamina = math.min(S.Max, State.Stamina + S.Regen * dt * (moving and 0.6 or 1))
	end

	-- speed
	local M = Config.Movement
	local speed = M.Walk
	if State.Sprinting then
		speed = M.Sprint
	elseif State.Prone then
		speed = M.Prone
	elseif State.Crouching then
		speed = M.Crouch
	elseif State.Aiming then
		speed = M.Aim
	end
	speed *= weaponSpeedMult()
	if downed or State.Mounted or State.Bipod or State.MenuOpen then
		speed = 0
	end
	local canLean = onFoot() and Stances.canLean(State.Stance or "Stand") and not State.Sprinting and not State.Bipod
	if padLeanHeld and canLean then
		speed = 0 -- the left stick leans instead of walking
	end
	topSpeed = speed
	hardStop = downed or State.Mounted or State.Bipod or State.MenuOpen or false
	if not Config.Inertia.Enabled then
		hum.WalkSpeed = speed
	end
	hum.JumpHeight = (State.Stamina >= S.JumpCost and not downed and not State.Crouching and not State.Prone and not State.Mounted) and 4.5 or 0

	-- stance: give up on an unanswered prediction and take the server's value
	if pendingStance and now - pendingAt > PENDING_TIMEOUT then
		pendingStance = nil
		Movement.applyStance(char:GetAttribute("Stance"))
	end
	-- body height and camera: ease toward the predicted stance (the server sets
	-- the same HipHeight when it accepts, so the two meet)
	if defaultHip then
		local stance = State.Stance or "Stand"
		local target = Stances.hipHeight(stance, defaultHip)
		local k = math.min(1, dt * (State.Prone and 5 or 10))
		if math.abs(hum.HipHeight - target) > 0.01 then
			hum.HipHeight += (target - hum.HipHeight) * k
		end
		stanceCam = stanceCam:Lerp(Stances.List[stance].Camera, k)
	end

	-- lean: wanted amount, clamped by walls, eased in
	local want = 0
	if canLean then
		if padLeanHeld then
			want = Controls.moveStickX()
		else
			want = (leanRightHeld and 1 or 0) - (leanLeftHeld and 1 or 0)
		end
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if want ~= 0 and root then
		want = math.sign(want) * math.min(math.abs(want), leanRoomToward(math.sign(want), root))
	end
	-- critically damped spring: starts gently, settles without overshoot; heavier
	-- weapons lean slower (frequency falls with sqrt(weight))
	local lean = State.Lean or 0
	local omega = Config.Inertia.LeanFreq * 2 * math.pi / math.sqrt(math.max(weaponWeight(), 0.5))
	local ldt = math.min(dt, 0.1)
	local n = math.max(1, math.ceil(ldt / (1 / 120)))
	local h = ldt / n
	for _ = 1, n do
		local a = (want - lean) * omega * omega - leanVel * 2 * omega
		leanVel += a * h
		lean += leanVel * h
	end
	lean = math.clamp(lean, -1, 1)
	-- never into a wall: clamp to the room on the side we're actually leaning
	if root and math.abs(lean) > 0.01 then
		local room = leanRoomToward(math.sign(lean), root)
		if math.abs(lean) > room then
			lean = math.sign(lean) * room
			leanVel = 0
		end
	end
	if want == 0 and math.abs(lean) < 0.005 and math.abs(leanVel) < 0.05 then
		lean = 0
		leanVel = 0
	end
	State.Lean = lean
	State.LeanVel = leanVel
	local leanOffset, roll = Stances.leanCamera(lean)
	State.LeanRoll = roll -- applied to the camera by WeaponController after the camera updates
	-- the only writer of CameraOffset: stance eye position + lean + bipod seating shift
	hum.CameraOffset = stanceCam + leanOffset + Vector3.new(0, State.BipodShift or 0, 0)

	-- send our aim (pitch, lean) for other players' view of us; unreliable, see AimNet
	if now - lastLook > 1 / AimNet.SEND_RATE and not State.Mounted then
		lastLook = now
		local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
		AimNet.send(pitch, State.Lean or 0)
	end
end

function Movement.init()
	Controls.on("Sprint", onSprint)
	Controls.on("Crouch", onCrouch)
	Controls.on("Prone", onProne)
	Controls.on("LeanLeft", leanKey(-1))
	Controls.on("LeanRight", leanKey(1))
	Controls.on("LeanMode", onLeanMode)
	Remotes.Stance.OnClientEvent:Connect(onServerStance)
	RunService.Heartbeat:Connect(update)
	if Config.Inertia.Enabled then
		RunService.PreRender:Connect(function(dt)
			inputMove = Controls.moveVector()
			inputJump = Controls.jumpHeld()
			local look = camera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 1e-3 then
				-- looking straight up / down: use the camera's up vector for heading
				local up = camera.CFrame.UpVector * math.sign(-look.Y)
				flat = Vector3.new(up.X, 0, up.Z)
			end
			if flat.Magnitude > 1e-3 then
				viewFlat = flat.Unit
			end
			applyInertia(dt)
		end)
		setRobloxControls(false)
		if SP.DevComputerMovementMode ~= Enum.DevComputerMovementMode.Scriptable then
			warn("[Movement] StarterPlayer.DevComputerMovementMode should be Scriptable for inertia; Roblox's controls will fight it")
		end
	end
end

return Movement
