--!strict
-- Shared building blocks for spell looks (A: VFX overhaul). Owner: A.
-- SpellLooks builds every school's cast, flight, impact and manifestation from these. All of it is client-side
-- decoration of what the server already decided: anchored, non-colliding, unqueryable, removed by Debris, and held
-- to a part budget so a busy round can't flood a phone. Meshes are the shared Blender set (AssetRegistry VfxMesh*,
-- tools/blender/vfx_meshes.py); until a mesh is in the place a glowing ellipsoid of the same size stands in.

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ArenaView = require("./ArenaView")
local AssetRegistry = require("@game/ReplicatedStorage/Shared/Art/AssetRegistry")

local VfxKit = {}

VfxKit.MaxParts = 260 -- performance budget: kit parts alive at once; pieces past it are built but never shown
VfxKit.ShakeBinding = "ArcaneVfxShake"

-- Particle textures that ship with every Roblox client (no upload needed).
VfxKit.Textures = table.freeze({
	Spark = "rbxasset://textures/particles/sparkles_main.dds",
	Fire = "rbxasset://textures/particles/fire_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
})

-- Each mesh's size in studs at scale 1 (Roblox axes), as its uploaded MeshPart measures. A crystal's tip, a
-- slash's cutting edge and a petal's tip point forward (-Z, a CFrame's LookVector); a flame rises along +Y.
VfxKit.MeshSizes = table.freeze({
	Ring = Vector3.new(2.1, 0.06, 2.1),
	Slash = Vector3.new(3.94, 0.16, 1.65),
	Shard = Vector3.new(0.33, 0.29, 1.12),
	Lance = Vector3.new(0.62, 0.58, 4.15),
	Petal = Vector3.new(0.49, 0.31, 1.01),
	Flame = Vector3.new(0.62, 1.62, 0.46),
})

-- Parts shown so far. Parts of a cleaned-up effect are no longer in the workspace (they keep their parent model, so
-- that is not a test); they are dropped from the count when the budget is reached (cheaper than watching every part).
local live: { BasePart } = {}

local function prune()
	local kept = {}
	for _, part in live do
		if part:IsDescendantOf(Workspace) then
			table.insert(kept, part)
		end
	end
	live = kept
end

local function own(part: BasePart, parent: Instance, free: boolean?)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	if free then
		part.Parent = parent -- P10a: kept to a budget of its own (TelegraphFx), never taking spell effects' room
		return
	end
	if #live >= VfxKit.MaxParts then
		prune()
	end
	if #live < VfxKit.MaxParts then
		table.insert(live, part)
		part.Parent = parent
	end
end

function VfxKit.liveParts(): number
	prune()
	return #live
end

-- A holder for one effect's pieces, removed after `life` seconds.
function VfxKit.group(folder: Instance, life: number): Model
	local model = Instance.new("Model")
	model.Name = "SpellLook"
	model.Parent = folder
	Debris:AddItem(model, life)
	return model
end

function VfxKit.tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(math.max(seconds, 0.01), style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		goal
	)
	tween:Play()
	return tween
end

-- A glowing part. `shape` Ball keeps it round; the default is a block.
function VfxKit.part(
	parent: Instance,
	color: Color3,
	size: Vector3,
	cframe: CFrame,
	shape: Enum.PartType?,
	free: boolean? -- P10a: outside this budget (a caller with its own cap)
): BasePart
	local part = Instance.new("Part")
	part.Shape = shape or Enum.PartType.Block
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	own(part, parent, free)
	return part
end

-- One of the shared meshes (MeshSizes) at `scale`, glowing in `color`.
function VfxKit.mesh(
	parent: Instance,
	name: string,
	scale: number,
	color: Color3,
	cframe: CFrame,
	free: boolean? -- P10a: as VfxKit.part
): BasePart
	local size = (VfxKit.MeshSizes :: any)[name] * scale
	local template = ArenaView.findAsset("VfxMesh" .. name)
	local part: BasePart
	if template and template:IsA("MeshPart") then
		part = template:Clone()
	else
		part = Instance.new("Part")
		local shape = Instance.new("SpecialMesh")
		shape.MeshType = Enum.MeshType.Sphere
		shape.Parent = part
	end
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	own(part, parent, free)
	return part
end

-- A ball of light that swells and fades, lighting the arena around it.
function VfxKit.flash(parent: Instance, at: Vector3, color: Color3, radius: number, seconds: number, reduce: boolean)
	-- A pop, not a bubble: it swells fast and is mostly gone by mid-beat, so what it lights stays readable.
	local ball = VfxKit.part(parent, color, Vector3.one * radius * 0.6, CFrame.new(at), Enum.PartType.Ball)
	ball.Transparency = if reduce then 0.5 else 0.05
	VfxKit.tween(ball, seconds, { Size = Vector3.one * radius * 1.4, Transparency = 1 }, Enum.EasingStyle.Quart)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = math.min(radius * 6, 40)
	light.Brightness = if reduce then 1.5 else 5
	light.Shadows = false
	light.Parent = ball
	VfxKit.tween(light, seconds * 1.5, { Brightness = 0 })
	return ball
end

-- A shockwave ring whose axis is `cframe`'s up, growing from radius `from` to `to` as it fades.
function VfxKit.ring(parent: Instance, cframe: CFrame, color: Color3, from: number, to: number, seconds: number)
	local unit = VfxKit.MeshSizes.Ring.X / 2
	local ring = VfxKit.mesh(parent, "Ring", from / unit, color, cframe)
	ring.Transparency = 0.05
	VfxKit.tween(ring, seconds, { Size = VfxKit.MeshSizes.Ring * (to / unit), Transparency = 1 })
	return ring
end

export type BurstOptions = {
	count: number,
	speed: NumberRange,
	size: number,
	life: number,
	texture: string?,
	spread: number?, -- degrees around the holder's up; 180 = every way
	drag: number?,
	accel: Vector3?,
	spin: number?, -- degrees per second
	fade: Color3?, -- color at the end of each particle's life
	glow: number?, -- LightEmission, 0 to 1
}

-- A particle emitter on `holder`, off until emitted or enabled (streams set Rate and Enabled themselves).
function VfxKit.particles(holder: BasePart, color: Color3, o: BurstOptions): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = o.texture or VfxKit.Textures.Spark
	emitter.Color = ColorSequence.new(color, o.fade or color)
	emitter.LightEmission = o.glow or 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, o.size), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(o.life * 0.6, o.life)
	emitter.Speed = o.speed
	local spread = o.spread or 180
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Drag = o.drag or 0
	emitter.Acceleration = o.accel or Vector3.zero
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-(o.spin or 0), o.spin or 0)
	emitter.Parent = holder
	return emitter
end

-- A one-off burst of particles at `cframe`, flying along its up direction.
function VfxKit.burst(parent: Instance, cframe: CFrame, color: Color3, o: BurstOptions): ParticleEmitter
	local holder = VfxKit.part(parent, color, Vector3.one * 0.2, cframe)
	holder.Transparency = 1
	local emitter = VfxKit.particles(holder, color, o)
	if holder.Parent and o.count > 0 then
		emitter:Emit(o.count)
	end
	return emitter
end

-- Runs `step(alpha)` every frame for `seconds` (alpha 0 to 1), stopping early once `root` is cleaned up.
function VfxKit.animate(root: Instance, seconds: number, step: (alpha: number) -> ())
	local start = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local alpha = math.min((os.clock() - start) / math.max(seconds, 0.01), 1)
		if not root.Parent then
			connection:Disconnect()
			return
		end
		step(alpha)
		if alpha >= 1 then
			connection:Disconnect()
		end
	end)
end

-- A glowing ribbon behind a moving part, `width` studs across (always facing the camera).
function VfxKit.trail(part: BasePart, color: Color3, width: number, life: number, fade: Color3?): Trail
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, width / 2, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -width / 2, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.FaceCamera = true
	trail.Lifetime = life
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Color = ColorSequence.new(color, fade or color)
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = part
	return trail
end

local function segment(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3, glow: number): BasePart
	local length = (b - a).Magnitude
	local piece = VfxKit.part(parent, color, Vector3.new(width, width, length + width), CFrame.lookAt((a + b) / 2, b))
	piece.Transparency = glow
	return piece
end

export type BoltOptions = {
	width: number,
	jag: number, -- how far the bolt wanders from a straight line, in studs
	forks: number,
	seconds: number,
	reduce: boolean,
	rng: Random?,
}

-- Lightning from `from` to `to`: a white-hot core in a colored glow, with forks, that flickers and fades. Returns the
-- bolt's corner points so callers can hang sparks on it.
function VfxKit.bolt(parent: Instance, from: Vector3, to: Vector3, color: Color3, o: BoltOptions): { Vector3 }
	local rng = o.rng or Random.new()
	local direction = to - from
	local length = direction.Magnitude
	local steps = math.clamp(math.floor(length / 2.2), 3, 14)
	local forward = direction.Unit
	local side = forward:Cross(if math.abs(forward.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit
	local up = side:Cross(forward)
	local points = { from }
	for i = 1, steps - 1 do
		local t = i / steps
		local pinch = math.sin(math.pi * t)
		local wander = (side * rng:NextNumber(-1, 1) + up * rng:NextNumber(-1, 1)) * o.jag * pinch
		table.insert(points, from + direction * t + wander)
	end
	table.insert(points, to)
	local pieces: { BasePart } = {}
	local core = color:Lerp(Color3.new(1, 1, 1), 0.65)
	for i = 1, #points - 1 do
		table.insert(pieces, segment(parent, points[i], points[i + 1], o.width, core, 0))
		table.insert(pieces, segment(parent, points[i], points[i + 1], o.width * 3, color, 0.55))
	end
	for _ = 1, o.forks do
		local at = points[rng:NextInteger(2, math.max(2, #points - 1))]
		local bend = (side * rng:NextNumber(-1, 1) + up * rng:NextNumber(-0.6, 0.6)).Unit
		local tip = at + (forward * 0.6 + bend).Unit * length * rng:NextNumber(0.15, 0.3)
		local mid = (at + tip) / 2 + bend * o.jag * 0.4
		table.insert(pieces, segment(parent, at, mid, o.width * 0.6, core, 0.1))
		table.insert(pieces, segment(parent, mid, tip, o.width * 0.45, core, 0.2))
	end
	if not o.reduce then
		task.delay(o.seconds * 0.25, function()
			for _, piece in pieces do
				piece.Transparency = math.min(1, piece.Transparency + 0.6)
			end
			task.wait(0.04)
			for _, piece in pieces do
				piece.Transparency = math.max(0, piece.Transparency - 0.6)
			end
		end)
	end
	for _, piece in pieces do
		VfxKit.tween(piece, o.seconds, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	return points
end

-- Camera shake for a heavy landing. Skipped with reduce motion and whenever the battle camera isn't in charge; the
-- camera goes back exactly where it was when the shaking stops.
local shake = { strength = 0, ends = 0, length = 1, base = CFrame.identity, bound = false }

function VfxKit.shake(strength: number, seconds: number, reduce: boolean)
	local camera = Workspace.CurrentCamera
	if reduce or strength <= 0 or not camera or camera.CameraType ~= Enum.CameraType.Scriptable then
		return
	end
	local now = os.clock()
	shake.strength = math.max(shake.strength, strength)
	shake.ends = math.max(shake.ends, now + seconds)
	shake.length = math.max(shake.ends - now, 0.01)
	if shake.bound then
		return
	end
	shake.bound = true
	shake.base = camera.CFrame
	local seed = math.random() * 100
	RunService:BindToRenderStep(VfxKit.ShakeBinding, Enum.RenderPriority.Camera.Value + 1, function()
		local t = os.clock()
		local scriptable = camera.CameraType == Enum.CameraType.Scriptable
		if t >= shake.ends or not scriptable then
			RunService:UnbindFromRenderStep(VfxKit.ShakeBinding)
			shake.bound = false
			shake.strength = 0
			if scriptable then
				camera.CFrame = shake.base
			end
			return
		end
		local s = shake.strength * ((shake.ends - t) / shake.length) ^ 2
		local x = math.noise(seed, t * 22) * s
		local y = math.noise(seed + 7, t * 22) * s
		local roll = math.noise(seed + 13, t * 18) * s * 0.03
		camera.CFrame = shake.base * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, roll)
	end)
end

function VfxKit.sound(parent: Instance, key: string, at: Vector3, pitch: number?)
	local id = AssetRegistry.contentId(key)
	if not id then
		return
	end
	local holder = VfxKit.part(parent, Color3.new(), Vector3.one * 0.2, CFrame.new(at))
	holder.Transparency = 1
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = AssetRegistry.volume(key)
	sound.PlaybackSpeed = (pitch or 1) * (0.95 + math.random() * 0.1)
	sound.RollOffMinDistance = 60
	sound.Parent = holder
	sound:Play()
end

-- The caster's casting gesture: a player character plays its own avatar's point animation (from its Animate script),
-- so no animation upload is needed. Enemies and figures without one keep their pose.
function VfxKit.gesture(view: ArenaView.ArenaView, id: string, seconds: number)
	local character = ArenaView.characterAt(view, id)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local animate = character and character:FindFirstChild("Animate")
	local point = animate and animate:FindFirstChild("point")
	local animation = point and point:FindFirstChildWhichIsA("Animation")
	if not (animator and animation) then
		return
	end
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(animation :: Animation)
	end)
	if ok and track then
		track.Priority = Enum.AnimationPriority.Action
		track:Play(0.1)
		task.delay(seconds, function()
			track:Stop(0.25)
		end)
	end
end

-- True on phones and other small screens: looks trim their particle counts there.
function VfxKit.small(): boolean
	local camera = Workspace.CurrentCamera
	return camera ~= nil and camera.ViewportSize.X < 900
end

return VfxKit
