--[[
	Projectiles (client): flies every bullet the client knows about with the shared
	Ballistics module (same fixed step as the server) and draws tracers and impacts.

	Own bullets report body hits to the server (Remotes.Hit). Other players' bullets
	are visual only, but they cause suppression and whiz/crack sounds when they pass close.
	Bodies are hit through their server-owned hitboxes (char.Hitboxes, see Stances);
	the visible limbs and accessories let bullets through.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Ballistics = require(Gunplay.Ballistics)
local Stances = require(Gunplay.Stances)
local Sounds = require(Gunplay.Sounds)
local Remotes = Gunplay.Remotes

local State = require(script.Parent.State)
local Fx = require(script.Parent.Fx)

local player = Players.LocalPlayer
local STEP = Config.BulletStep

local Projectiles = {}
local active = {}

-- tracer part pool
local pool = {}
local function getTracer(bright: boolean): Part
	local p = table.remove(pool)
	if not p then
		p = Instance.new("Part")
		p.Name = "Tracer"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
	end
	if bright then
		p.Color = Color3.fromRGB(255, 120, 60)
		p.Transparency = 0.05
		p.Size = Vector3.new(0.09, 0.09, 1)
	else
		p.Color = Color3.fromRGB(255, 236, 200)
		p.Transparency = 0.82
		p.Size = Vector3.new(0.035, 0.035, 1)
	end
	p.Parent = Fx.Folder
	return p
end
local function freeTracer(p: Part)
	p.Parent = nil
	table.insert(pool, p)
end

local function humanoidModel(inst: Instance): Model?
	local parent = inst.Parent
	if parent and parent:IsA("Model") and parent:FindFirstChildOfClass("Humanoid") then
		return parent
	end
	return nil
end

local function classify(inst: Instance)
	if Stances.hitboxOwner(inst) then
		return "body"
	end
	if inst.Parent and inst.Parent:IsA("Accessory") then
		return "ignore"
	end
	local model = humanoidModel(inst)
	if model then
		-- a visible limb: bodies with hitboxes are only hit through those
		return model:FindFirstChild(Stances.FolderName) and "ignore" or "body"
	end
	if inst:IsA("BasePart") and not inst.CanCollide and inst.Transparency >= 0.9 then
		return "ignore"
	end
	return nil
end

local function impactSound(pos: Vector3, material: Enum.Material, flesh: boolean)
	local list = flesh and Sounds.Impact.Flesh or (Fx.isWood(material) and Sounds.Impact.Wood or Sounds.Impact.Hard)
	Sounds.play3D(Sounds.pick(list), pos, { Min = 4, Max = 140, Volume = 0.8 })
end

--[[
	opts:
	  Local     = true for the local player's own shot (reports hits)
	  ShotId    = id sent with Fire
	  Shooter   = Player who fired (nil for local)
	  Tracer    = draw a bright tracer
	  Ignore    = extra instances the ray should skip (shooter character, emplacement)
]]
function Projectiles.fire(origin: Vector3, dir: Vector3, caliber: string, opts)
	local ignore = { workspace.CurrentCamera, Fx.Folder }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local tp = workspace:FindFirstChild("GunplayWorldGuns")
	if tp then
		table.insert(ignore, tp)
	end
	if opts.Ignore then
		for _, inst in ipairs(opts.Ignore) do
			table.insert(ignore, inst)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true

	local b = {
		S = Ballistics.new(origin, dir, caliber),
		Params = params,
		Acc = 0,
		Prev = origin,
		Local = opts.Local == true,
		ShotId = opts.ShotId,
		Shooter = opts.Shooter,
		TracerPart = getTracer(opts.Tracer == true),
		Bright = opts.Tracer == true,
		NearMissDone = false,
		Enemy = opts.Shooter ~= nil and (opts.Shooter.Team == nil or opts.Shooter.Team ~= player.Team),
	}
	table.insert(active, b)
end

local function onEvent(b)
	return function(kind, res, s, dir, exitPos)
		if kind == "body" then
			Fx.blood(res.Position, dir)
			impactSound(res.Position, res.Material, true)
			if b.Local and b.ShotId then
				Remotes.Hit:FireServer(b.ShotId, res.Instance, res.Position)
				State.emit("LocalHit", res.Instance, res.Position)
			end
		elseif kind == "impact" then
			Fx.impact(res.Position, res.Normal, res.Material, res.Instance)
			impactSound(res.Position, res.Material, false)
		elseif kind == "penetrate" then
			Fx.impact(res.Position, res.Normal, res.Material, res.Instance)
			if exitPos then
				Fx.impact(exitPos, dir, res.Material, nil)
			end
		end
	end
end

local function nearMiss(b, p0: Vector3, p1: Vector3)
	if b.NearMissDone or not b.Enemy then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local cp, t = Ballistics.closestOnSegment(p0, p1, camPos)
	local d = (cp - camPos).Magnitude
	if d < Config.Suppression.Radius and t > 0 and t < 1 then
		b.NearMissDone = true
		local strength = 1 - d / Config.Suppression.Radius
		State.Suppression = math.min(1, State.Suppression + Config.Suppression.PerNearMiss * (0.4 + 0.6 * strength))
		if b.S.Cal.Supersonic then
			Sounds.play3D(Sounds.pick(Sounds.Whiz), cp, { Min = 2, Max = 40, Volume = 1.2, Speed = 1.15 })
		else
			Sounds.play3D(Sounds.pick(Sounds.Whiz), cp, { Min = 2, Max = 25, Volume = 0.7, Speed = 0.85 })
		end
		State.emit("NearMiss", strength)
	end
end

local function update(dt: number)
	local i = 1
	while i <= #active do
		local b = active[i]
		local s = b.S
		b.Acc += dt
		local alive = s.Alive
		local handler = onEvent(b)
		local steps = 0
		while alive and b.Acc >= STEP and steps < 8 do
			b.Acc -= STEP
			steps += 1
			local p0 = s.Pos
			b.Prev = p0
			alive = Ballistics.step(s, STEP, b.Params, classify, handler)
			nearMiss(b, p0, s.Pos)
		end
		-- draw: streak from slightly behind the interpolated head to the head
		local head = s.Pos
		if alive then
			local alpha = math.clamp(b.Acc / STEP, 0, 1)
			head = s.Pos + s.Vel * (STEP * alpha)
		end
		local tailLen = math.min((head - b.Prev).Magnitude, b.Bright and 14 or 8)
		local dir = s.Vel.Magnitude > 0 and s.Vel.Unit or Vector3.zAxis
		if tailLen > 0.05 then
			local tail = head - dir * tailLen
			b.TracerPart.Size = Vector3.new(b.TracerPart.Size.X, b.TracerPart.Size.Y, tailLen)
			b.TracerPart.CFrame = CFrame.lookAt((head + tail) * 0.5, head)
		end
		if not alive then
			freeTracer(b.TracerPart)
			table.remove(active, i)
		else
			i += 1
		end
	end
end

RunService.Heartbeat:Connect(update)

return Projectiles
