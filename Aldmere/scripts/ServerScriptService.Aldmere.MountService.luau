-- Horses: spawning, mounting and dismounting, riderless / NPC-ridden movement, the rider's aim, rearing and death.
-- A player-ridden horse's physics belong to its rider, whose client steers it (HorseClient, HorseMotor). Everything
-- else is driven here with the same HorseMotor. Horses are combatants (CombatService.RegisterMount) so they can be
-- hit; their riders are linked both ways (rider.mountC = horse, horse.riderC = rider) and also get:
--   character attributes CMounted (bool) and CAimYaw (radians, + = left of the horse's heading), and an
--   ObjectValue "Mount" pointing at the horse model; horse attributes Ridden, RearT (server time of the last rear),
--   BumpT (server time it last trampled someone: the rider's client takes the speed off).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Aldmere")
local Config = require(Shared.Config)
local Data = require(Shared.Weapons)
local HorseVisuals = require(Shared.HorseVisuals)
local HorseMotor = require(Shared.HorseMotor)
local CombatService = require(script.Parent.CombatService)

local MountService = {}

local horses: { [Model]: any } = {}
local folder = workspace:FindFirstChild("Horses") or Instance.new("Folder")
folder.Name = "Horses"
folder.Parent = workspace

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function setOwner(h, player: Player?)
	local root = h.model.PrimaryPart
	if root and root:IsDescendantOf(workspace) and not root.Anchored then
		pcall(function()
			root:SetNetworkOwner(player)
		end)
	end
end

-- Seat / unseat bookkeeping (runs whenever the seat's occupant changes, whoever caused it).
local function onOccupant(h)
	local occ = h.seat.Occupant
	if occ then
		local c = CombatService.Get(occ.Parent :: Model)
		if not c or c.isMount then
			return
		end
		h.riderC = c
		h.c.riderC = c
		c.mountC = h.c
		c.horse = h
		c.aimLook = flat(h.model.PrimaryPart.CFrame.LookVector).Unit
		local link = Instance.new("ObjectValue")
		link.Name = "Mount"
		link.Value = h.model
		link.Parent = c.model
		c.model:SetAttribute("CMounted", true)
		c.model:SetAttribute("CAimYaw", 0)
		h.model:SetAttribute("Ridden", true)
		h.prompt.Enabled = false
		h.motor = HorseMotor.New(h.model)
		setOwner(h, c.player)
		h.diedConn = c.humanoid.Died:Connect(function()
			MountService.Dismount(c)
		end)
	else
		local c = h.riderC
		if c then
			c.mountC = nil
			c.horse = nil
			c.aimLook = nil
			if c.state == "Couch" then
				CombatService.Couch(c) -- lift it
			end
			local link = c.model:FindFirstChild("Mount")
			if link then
				link:Destroy()
			end
			c.model:SetAttribute("CMounted", false)
			c.model:SetAttribute("CAimYaw", 0)
		end
		if h.diedConn then
			h.diedConn:Disconnect()
			h.diedConn = nil
		end
		h.riderC = nil
		h.c.riderC = nil
		h.npcThrottle, h.npcSteer = 0, 0
		h.model:SetAttribute("Ridden", false)
		if h.model.Parent and h.c.state ~= "Dead" then
			h.prompt.Enabled = true
			-- the server takes the horse back and lets it coast to a stop from its current speed
			h.motor = HorseMotor.New(h.model)
			h.motor.speed = flat(h.model.PrimaryPart.AssemblyLinearVelocity):Dot(h.model.PrimaryPart.CFrame.LookVector)
			setOwner(h, nil)
		end
	end
end

-- cf: where the horse stands, at ground level, facing its LookVector. opts.parent: the folder it goes in (default
-- workspace.Horses); opts.noRespawn: battle horses stay dead.
function MountService.Spawn(defId: string, bardingId: string?, cf: CFrame, name: string?, opts: { parent: Instance?, noRespawn: boolean? }?)
	local def = Data.Horses[defId]
	local barding = Data.Barding[bardingId or "None"] or Data.Barding.None
	local model = HorseVisuals.Build(def, barding)
	model.Name = name or def.name
	model:PivotTo(cf + Vector3.new(0, HorseVisuals.RootHeight, 0))
	model.Parent = opts and opts.parent or folder
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	for _, st in { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.Climbing,
		Enum.HumanoidStateType.Seated, Enum.HumanoidStateType.Swimming } do
		hum:SetStateEnabled(st, false)
	end
	local c = CombatService.RegisterMount(model, { armor = barding.armor })
	local seat = model:FindFirstChild("HorseSeat") :: Seat
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MountPrompt"
	prompt.ActionText = "Mount"
	prompt.ObjectText = if barding.id == "None" then def.name else (def.name .. " · " .. barding.name)
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = Config.Horse.MountRange
	prompt.RequiresLineOfSight = false
	prompt.Parent = model.PrimaryPart
	local h = {
		model = model,
		c = c,
		seat = seat,
		prompt = prompt,
		motor = HorseMotor.New(model),
		spawn = { defId, bardingId, cf, name },
		npcThrottle = 0,
		npcSteer = 0,
		rearUntil = 0,
		noRespawn = opts ~= nil and opts.noRespawn == true,
	}
	c.horse = h
	horses[model] = h
	setOwner(h, nil)
	prompt.Triggered:Connect(function(player)
		MountService.Mount(CombatService.Get(player.Character), h)
	end)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		onOccupant(h)
	end)
	model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			horses[model] = nil
		end
	end)
	return h
end

local function findHorse(ref: any)
	if type(ref) == "table" then
		return ref
	end
	for model, h in horses do
		if model == ref or model.Name == ref then
			return h
		end
	end
	return nil
end

-- Seat c on the horse (h: the horse record, its model or its name). force skips the distance check (CombatDebug).
function MountService.Mount(c, ref: any, force: boolean?): boolean
	local h = findHorse(ref)
	if not c or not h or c.isMount or c.mountC or h.riderC or c.state == "Dead" or h.c.state == "Dead" then
		return false
	end
	if c.state ~= "Idle" and c.state ~= "Block" then
		return false
	end
	if not force and (c.root.Position - h.model.PrimaryPart.Position).Magnitude > Config.Horse.MountRange + 4 then
		return false
	end
	CombatService.Unblock(c)
	h.seat:Sit(c.humanoid)
	return true
end

-- Off the horse, onto the ground beside it (its left side).
function MountService.Dismount(c)
	local h = c and c.horse
	if not h then
		return
	end
	local weld = h.seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	c.humanoid.Sit = false
	if c.humanoid.Health > 0 then
		local root = h.model.PrimaryPart :: BasePart
		c.model:PivotTo(CFrame.new((root.CFrame * CFrame.new(-3.4, -root.Size.Y / 2 + 3, 0)).Position) * root.CFrame.Rotation)
	end
	if h.seat.Occupant == nil and h.riderC == c then
		onOccupant(h)
	end
end

-- The rider's look direction (from their client while mounted; NPCs: from CombatDebug). Their attacks go this way and
-- their upper body turns toward it, up to MaxAimYaw off the horse's heading.
function MountService.Aim(c, look: Vector3)
	local h = c and c.horse
	if not h or typeof(look) ~= "Vector3" then
		return
	end
	local l = flat(look)
	local f = flat(h.model.PrimaryPart.CFrame.LookVector)
	if l.Magnitude < 1e-3 or f.Magnitude < 1e-3 then
		return
	end
	l, f = l.Unit, f.Unit
	local yaw = math.atan2(f:Cross(l).Y, f:Dot(l))
	local clamped = math.clamp(yaw, -Config.Horse.MaxAimYaw, Config.Horse.MaxAimYaw)
	if clamped ~= yaw then
		l = (CFrame.fromAxisAngle(Vector3.yAxis, clamped) * f).Unit
	end
	c.aimLook = l
	c.model:SetAttribute("CAimYaw", math.floor(clamped * 50 + 0.5) / 50)
end

-- Make a horse rear: it stops dead for RearTime and its rider is knocked off balance.
function MountService.Rear(ref: any)
	local h = if type(ref) == "table" and ref.isMount then ref.horse else findHorse(ref)
	if not h or h.c.state == "Dead" or now() < h.rearUntil then
		return
	end
	h.rearUntil = now() + Config.Horse.RearTime
	h.model:SetAttribute("RearT", now())
	if h.riderC then
		CombatService.Interrupt(h.riderC, "Stagger", Config.Horse.RiderStaggerOnRear)
	end
end

-- NPC riders (CombatDebug): arg = { throttle, steer } (or a number for throttle alone).
function MountService.Drive(c, arg: any)
	local h = c and c.horse
	if not h then
		return
	end
	if type(arg) == "number" then
		h.npcThrottle, h.npcSteer = arg, 0
	elseif type(arg) == "table" then
		h.npcThrottle, h.npcSteer = arg[1] or 0, arg[2] or 0
	end
end

local function onMountDied(horseC)
	local h = horseC.horse
	if not h then
		return
	end
	local rider = h.riderC
	if rider then
		MountService.Dismount(rider)
		CombatService.Interrupt(rider, "Stagger", Config.Horse.RiderStaggerOnRear) -- thrown
	end
	h.prompt.Enabled = false
	local root = h.model.PrimaryPart :: BasePart
	root.CanCollide = false
	root.Anchored = true
	if h.noRespawn then
		return -- a battle horse: its body stays until the battle is cleared away
	end
	task.delay(Config.Horse.RespawnTime, function()
		local s = h.spawn
		h.model:Destroy()
		MountService.Spawn(s[1], s[2], s[3], s[4])
	end)
end

CombatService.OnRear = function(horseC)
	MountService.Rear(horseC)
end
CombatService.OnMountDied = onMountDied

-- Riderless and NPC-ridden horses (player-ridden ones are steered by their rider's client).
RunService.Heartbeat:Connect(function(dt)
	local t = now()
	for model, h in horses do
		if h.c.state == "Dead" or not model.Parent then
			continue
		end
		if h.riderC and h.riderC.player then
			continue
		end
		local ridden = h.riderC ~= nil
		HorseMotor.Step(h.motor, if ridden then h.npcThrottle else 0, if ridden then h.npcSteer else 0, dt, t < h.rearUntil)
		HorseMotor.Apply(model, h.motor)
	end
end)

-- Trampling: a ridden horse at speed knocks down whoever is in front of it (friend or foe), once per target per
-- second or so, and loses some momentum each time.
local trampleClock = 0
local bumped: { [any]: { [any]: number } } = {}
RunService.Heartbeat:Connect(function(dt)
	trampleClock += dt
	if trampleClock < 0.1 then
		return
	end
	trampleClock = 0
	local t = now()
	for model, h in horses do
		if not h.riderC or h.c.state == "Dead" or not model.Parent then
			continue
		end
		local root = model.PrimaryPart :: BasePart
		local v = flat(root.AssemblyLinearVelocity)
		local speed = v.Magnitude
		if speed < Config.Horse.TrampleMinSpeed then
			continue
		end
		local fwd = v.Unit
		local seen = bumped[h] or {}
		bumped[h] = seen
		for _, d in CombatService.All() do
			local sameSide = h.riderC.team ~= nil and d.team == h.riderC.team -- riders steer round their own side
			if d ~= h.c and d ~= h.riderC and not d.isMount and not d.mountC and d.state ~= "Dead" and not sameSide and (seen[d] or 0) < t then
				local off = flat(d.root.Position - root.Position)
				local along = off:Dot(fwd)
				local side = (off - fwd * along).Magnitude
				if along > 0 and along < Config.Horse.TrampleReach and side < Config.Horse.TrampleHalfWidth
					and math.abs(d.root.Position.Y - root.Position.Y) < 5 then
					seen[d] = t + 1.2
					CombatService.Trample(d, h.riderC, speed, fwd)
					model:SetAttribute("BumpT", t)
					if not h.riderC.player then
						h.motor.speed *= Config.Horse.TrampleSlow
					end
				end
			end
		end
	end
end)

-- Put a yard horse back at its post, fresh (used when a battle is cleared away). Battle horses have no post.
function MountService.SendHome(h)
	if not h or h.noRespawn or not h.model.Parent then
		return
	end
	if h.riderC then
		MountService.Dismount(h.riderC)
	end
	local s = h.spawn
	h.model:Destroy()
	return MountService.Spawn(s[1], s[2], s[3], s[4])
end

function MountService.Get(model: Model)
	return horses[model]
end

function MountService.All()
	return horses
end

return MountService
