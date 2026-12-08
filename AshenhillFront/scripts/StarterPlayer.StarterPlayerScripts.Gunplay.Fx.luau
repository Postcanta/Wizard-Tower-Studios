--[[
	Fx (client): muzzle flash, smoke, ejected cases, impacts, bullet holes, blood.
	Uses only Roblox's built-in particle textures, so nothing needs uploading.
]]

local Debris = game:GetService("Debris")

local Fx = {}

local TEX_FIRE = "rbxasset://textures/particles/fire_main.dds"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local fxFolder = Instance.new("Folder")
fxFolder.Name = "GunplayFx"
fxFolder.Parent = workspace
Fx.Folder = fxFolder

local function emitterFlash(): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Flash"
	e.Texture = TEX_FIRE
	e.LightEmission = 1
	e.Color = ColorSequence.new(Color3.fromRGB(255, 214, 140), Color3.fromRGB(255, 120, 40))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.1) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.035, 0.06)
	e.Speed = NumberRange.new(4, 9)
	e.SpreadAngle = Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Front
	e.LockedToPart = true
	e.Rate = 0
	return e
end

local function emitterSmoke(): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Smoke"
	e.Texture = TEX_SMOKE
	e.Color = ColorSequence.new(Color3.fromRGB(190, 186, 178))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.5, 1.1)
	e.Speed = NumberRange.new(1, 3)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Drag = 3
	e.Acceleration = Vector3.new(0, 1.5, 0)
	e.EmissionDirection = Enum.NormalId.Front
	e.Rate = 0
	return e
end

-- Adds flash/smoke emitters and a light to a muzzle Attachment (once).
function Fx.prepareMuzzle(att: Attachment)
	if att:FindFirstChild("Flash") then
		return
	end
	emitterFlash().Parent = att
	emitterSmoke().Parent = att
	local light = Instance.new("PointLight")
	light.Name = "Light"
	light.Color = Color3.fromRGB(255, 190, 110)
	light.Range = 14
	light.Brightness = 0
	light.Shadows = false
	light.Parent = att
end

function Fx.muzzle(att: Attachment, suppressed: boolean?, scale: number?)
	Fx.prepareMuzzle(att)
	local flash = att:FindFirstChild("Flash") :: ParticleEmitter
	local smoke = att:FindFirstChild("Smoke") :: ParticleEmitter
	local light = att:FindFirstChild("Light") :: PointLight
	scale = scale or 1
	if not suppressed then
		flash.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55 * scale), NumberSequenceKeypoint.new(1, 0.1 * scale) })
		flash:Emit(3)
		light.Brightness = 4
		task.delay(0.045, function()
			light.Brightness = 0
		end)
	end
	smoke:Emit(suppressed and 1 or 2)
end

-- Brass case flung from the ejection port (world-space, local only).
function Fx.ejectCase(cf: CFrame, rightVec: Vector3, big: boolean?)
	local p = Instance.new("Part")
	p.Name = "Case"
	p.Shape = Enum.PartType.Cylinder
	p.Size = big and Vector3.new(0.3, 0.07, 0.07) or Vector3.new(0.2, 0.05, 0.05)
	p.Material = Enum.Material.Metal
	p.Color = Color3.fromRGB(196, 150, 70)
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = cf
	p.Parent = fxFolder
	p.AssemblyLinearVelocity = rightVec * (10 + math.random() * 4) + Vector3.new(0, 7 + math.random() * 3, 0)
	p.AssemblyAngularVelocity = Vector3.new(math.random() * 30, math.random() * 30, math.random() * 30)
	Debris:AddItem(p, 1.6)
end

local MATERIAL_DUST = {
	[Enum.Material.Grass] = Color3.fromRGB(110, 96, 70),
	[Enum.Material.Ground] = Color3.fromRGB(120, 100, 75),
	[Enum.Material.Mud] = Color3.fromRGB(90, 72, 52),
	[Enum.Material.Sand] = Color3.fromRGB(190, 170, 130),
	[Enum.Material.Wood] = Color3.fromRGB(150, 115, 75),
	[Enum.Material.WoodPlanks] = Color3.fromRGB(150, 115, 75),
}

function Fx.isWood(mat: Enum.Material): boolean
	return mat == Enum.Material.Wood or mat == Enum.Material.WoodPlanks
end

local holes = {}
local MAX_HOLES = 150

function Fx.impact(pos: Vector3, normal: Vector3, material: Enum.Material, hitInst: Instance?)
	local a = Instance.new("Attachment")
	a.WorldCFrame = CFrame.lookAt(pos, pos + normal)
	a.Parent = workspace.Terrain
	local dust = emitterSmoke()
	dust.Color = ColorSequence.new(MATERIAL_DUST[material] or Color3.fromRGB(150, 148, 140))
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1.6) })
	dust.Speed = NumberRange.new(3, 7)
	dust.Acceleration = Vector3.new(0, -6, 0)
	dust.Parent = a
	dust:Emit(6)
	if material ~= Enum.Material.Grass and material ~= Enum.Material.Sand and material ~= Enum.Material.Mud then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = TEX_SPARK
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 200, 120))
		sparks.Size = NumberSequence.new(0.08)
		sparks.Lifetime = NumberRange.new(0.08, 0.2)
		sparks.Speed = NumberRange.new(10, 22)
		sparks.SpreadAngle = Vector2.new(40, 40)
		sparks.EmissionDirection = Enum.NormalId.Front
		sparks.Rate = 0
		sparks.Parent = a
		sparks:Emit(Fx.isWood(material) and 0 or 4)
	end
	Debris:AddItem(a, 2)

	-- bullet hole on static world geometry
	if hitInst and hitInst:IsA("BasePart") and hitInst.Anchored then
		local hole = Instance.new("Part")
		hole.Name = "Hole"
		hole.Anchored = true
		hole.CanCollide = false
		hole.CanQuery = false
		hole.CanTouch = false
		hole.CastShadow = false
		hole.Size = Vector3.new(0.14, 0.14, 0.02)
		hole.Color = Color3.fromRGB(28, 24, 20)
		hole.Material = Enum.Material.SmoothPlastic
		hole.CFrame = CFrame.lookAt(pos + normal * 0.012, pos + normal * 2) * CFrame.Angles(0, 0, math.random() * 6.28)
		hole.Parent = fxFolder
		table.insert(holes, hole)
		if #holes > MAX_HOLES then
			table.remove(holes, 1):Destroy()
		end
		Debris:AddItem(hole, 30)
	end
end

function Fx.blood(pos: Vector3, dir: Vector3)
	local a = Instance.new("Attachment")
	a.WorldCFrame = CFrame.lookAt(pos, pos + dir)
	a.Parent = workspace.Terrain
	local e = emitterSmoke()
	e.Color = ColorSequence.new(Color3.fromRGB(120, 10, 10))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.7) })
	e.Lifetime = NumberRange.new(0.25, 0.45)
	e.Speed = NumberRange.new(4, 8)
	e.Acceleration = Vector3.new(0, -20, 0)
	e.Parent = a
	e:Emit(8)
	Debris:AddItem(a, 1.5)
end

return Fx
