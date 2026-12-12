--!strict
-- Studio-side builder for the A10 arena, placeholder enemy and VFX templates. Owner: A.
-- Not synced by Rojo and not run by the game. `lune run tools/studio/make-arena-script` wraps this with the
-- data from ArenaBlueprint and the palette, and the result is run once in Studio (command bar or the Studio MCP).
-- It replaces only what it owns: Workspace.Arena, ReplicatedStorage.Assets.Enemies.HollowSentinel and .Thornling (G24),
-- and the six templates in ReplicatedStorage.Assets.Vfx. Particles use Roblox's built-in default texture (no asset ids).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

type Data = {
	origin: { x: number, y: number, z: number },
	arena: { any },
	enemy: { any },
	enemyRoot: string,
	thornling: { any }?,
	palette: { [string]: string },
	arenaOnly: boolean?, -- P10h: rebuild Workspace.Arena alone (the enemies and effect templates are left as they are)
}

return function(data: Data): string
	local function color(name: string): Color3
		return Color3.fromHex(assert(data.palette[name], name))
	end

	local function makePart(piece: any, origin: CFrame): BasePart
		local part = Instance.new("Part")
		part.Name = piece.name
		part.Anchored = true
		part.CanCollide = piece.collide
		part.CanTouch = false
		part.CanQuery = piece.collide
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Color = color(piece.color)
		part.Material = (Enum.Material :: any)[piece.material]
		part.Transparency = piece.transparency or 0
		part.CastShadow = part.Transparency < 1 and piece.material ~= "Neon"
		local at = origin * CFrame.new(piece.position.x, piece.position.y, piece.position.z)
		if piece.shape == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(piece.height, piece.radius * 2, piece.radius * 2)
			part.CFrame = at * CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis is X; turn it upright
		else
			part.Shape = if piece.shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
			part.Size = Vector3.new(piece.size.x, piece.size.y, piece.size.z)
			part.CFrame = at
		end
		if piece.light then
			local light = Instance.new("PointLight")
			light.Color = color(piece.light.color)
			light.Range = piece.light.range
			light.Brightness = piece.light.brightness
			light.Shadows = false
			light.Parent = part
		end
		if piece.prompt then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = piece.prompt.actionText
			prompt.ObjectText = piece.prompt.objectText
			prompt.HoldDuration = piece.prompt.holdSeconds
			prompt.MaxActivationDistance = piece.prompt.distance
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			CollectionService:AddTag(prompt, piece.prompt.tag)
		end
		for key, value in piece.attributes or {} do
			part:SetAttribute(key, value)
		end
		return part
	end

	local function folder(parent: Instance, name: string): Instance
		local existing = parent:FindFirstChild(name)
		if existing then
			return existing
		end
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end

	local function replace(parent: Instance, child: Instance)
		local old = parent:FindFirstChild(child.Name)
		if old then
			old:Destroy()
		end
		child.Parent = parent
	end

	-- Arena -------------------------------------------------------------------------------------------------
	local o = data.origin
	local origin = CFrame.new(o.x, o.y, o.z)
	local arena = Instance.new("Model")
	arena.Name = "Arena"
	for _, piece in data.arena do
		makePart(piece, origin).Parent = arena
	end
	arena.PrimaryPart = arena:FindFirstChild("Center") :: BasePart
	replace(Workspace, arena)
	if data.arenaOnly then
		return `built Arena ({#arena:GetChildren()} parts) only`
	end

	-- Enemy placeholder ---------------------------------------------------------------------------------------
	local assets = folder(ReplicatedStorage, "Assets")
	local enemies = folder(assets, "Enemies")
	local enemy = Instance.new("Model")
	enemy.Name = "HollowSentinel"
	for _, piece in data.enemy do
		makePart(piece, CFrame.identity).Parent = enemy
	end
	enemy.PrimaryPart = enemy:FindFirstChild(data.enemyRoot) :: BasePart
	enemy:SetAttribute("Placeholder", true)
	replace(enemies, enemy)

	-- Thornling placeholder (G24), same way.
	if data.thornling then
		local thornling = Instance.new("Model")
		thornling.Name = "Thornling"
		for _, piece in data.thornling do
			makePart(piece, CFrame.identity).Parent = thornling
		end
		thornling.PrimaryPart = thornling:FindFirstChild(data.enemyRoot) :: BasePart
		thornling:SetAttribute("Placeholder", true)
		replace(enemies, thornling)
	end

	-- VFX templates -------------------------------------------------------------------------------------------
	local vfx = folder(assets, "Vfx")

	local function effectPart(name: string, shape: Enum.PartType, size: Vector3, colorName: string, visible: boolean)
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = shape
		part.Size = size
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = color(colorName)
		part.Transparency = if visible then 0 else 1
		return part
	end

	local function emitter(parent: Instance, colorName: string, opts: { [string]: any })
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(color(colorName))
		e.LightEmission = 1
		e.Enabled = opts.enabled or false
		e.Rate = opts.rate or 20
		e.Lifetime = NumberRange.new(opts.life or 0.4, (opts.life or 0.4) * 1.5)
		e.Speed = NumberRange.new(opts.speed or 4, (opts.speed or 4) * 2)
		e.SpreadAngle = Vector2.new(opts.spread or 180, opts.spread or 180)
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, opts.size or 0.6),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		e.Acceleration = opts.accel or Vector3.zero
		e.Parent = parent
	end

	local function light(parent: Instance, colorName: string, range: number, brightness: number)
		local l = Instance.new("PointLight")
		l.Color = color(colorName)
		l.Range = range
		l.Brightness = brightness
		l.Shadows = false
		l.Parent = parent
	end

	local ember = effectPart("EmberProjectile", Enum.PartType.Ball, Vector3.new(1.2, 1.2, 1.2), "Ember", true)
	emitter(ember, "EmberGlow", { enabled = true, rate = 40, life = 0.3, speed = 1, size = 0.8 })
	light(ember, "EmberGlow", 10, 2)

	local lance = effectPart("GlacierProjectile", Enum.PartType.Block, Vector3.new(0.4, 0.4, 3), "Glacier", true)
	emitter(lance, "GlacierGlow", { enabled = true, rate = 30, life = 0.3, speed = 0.5, size = 0.4 })
	light(lance, "GlacierGlow", 8, 2)

	local shield = effectPart("GlacierShield", Enum.PartType.Ball, Vector3.new(7, 7, 7), "Glacier", true)
	shield.Material = Enum.Material.ForceField
	emitter(shield, "GlacierGlow", { rate = 6, life = 1.2, speed = 0.5, size = 0.3 })

	local strike = effectPart("TempestStrike", Enum.PartType.Block, Vector3.new(0.6, 1, 0.6), "Tempest", true)
	light(strike, "TempestGlow", 14, 3)

	local burn = effectPart("Burn", Enum.PartType.Block, Vector3.new(2, 1, 2), "Burn", false)
	emitter(burn, "Burn", { rate = 25, life = 0.6, speed = 3, spread = 25, size = 0.9, accel = Vector3.new(0, 4, 0) })
	light(burn, "Burn", 8, 1)

	local impact = effectPart("Impact", Enum.PartType.Ball, Vector3.new(1, 1, 1), "Gold", false)
	emitter(impact, "Gold", { life = 0.35, speed = 14, size = 0.7 })
	light(impact, "Gold", 12, 3)

	for _, template in { ember, lance, shield, strike, burn, impact } do
		template:SetAttribute("Placeholder", true)
		replace(vfx, template)
	end

	return `built Arena ({#arena:GetChildren()} parts), HollowSentinel, Thornling, {#vfx:GetChildren()} VFX templates`
end
