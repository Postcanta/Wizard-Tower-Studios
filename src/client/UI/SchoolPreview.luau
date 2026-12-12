--!strict
-- P10k: the school selection's preview: the player's own avatar in a ViewportFrame, lit in the school's colors, who
-- casts the school's glyph every few seconds (GlyphCasting moves the arm; ViewportFrames don't draw beams, so the
-- glyph is traced flat over the picture with GlyphSigil), in front of a flat, light ambience: embers, snowfall and
-- crystals, storm clouds and lightning, falling leaves and blossoms, wind ribbons (CardTheme's ornament picks it).
-- Owner: U. Everything lives under `root`: destroy() removes the model, the cast and every frame. Reduce motion: no
-- particles moving, no cast; the glyph shows whole.

local Players = game:GetService("Players")

local CardTheme = require("@game/ReplicatedStorage/Shared/Art/CardTheme")
local Glyphs = require("@game/ReplicatedStorage/Shared/Art/Glyphs")
local GlyphCasting = require("../Presentation/GlyphCasting")
local GlyphSigil = require("./GlyphSigil")

type Particle = {
	f: Frame,
	x: number,
	y: number,
	vx: number,
	vy: number,
	age: number,
	life: number,
	size: number,
	spin: number,
	wave: number,
}
type Colors = { deep: Color3, main: Color3, glow: Color3, dark: Color3 }

export type Preview = {
	root: Frame,
	gradient: UIGradient,
	stroke: UIStroke,
	ambience: Frame,
	viewport: ViewportFrame,
	world: WorldModel,
	camera: Camera,
	overlay: Frame,
	model: Model?,
	joints: { Motor6D }, -- the copy's joints, back to rest every frame (as an animation would), under the cast's moves
	school: string?,
	ornament: string,
	particles: { Particle },
	clouds: { Frame },
	bolt: { Frame },
	boltAt: number,
	boltOff: number,
	sigil: GlyphSigil.Sigil?,
	sigilSize: number,
	castAt: number,
	cast: { start: number, phases: Glyphs.Phases, holder: Instance? }?,
	shown: Colors,
	target: Colors,
	last: number,
	size: Vector2,
	reduce: boolean,
}

local SchoolPreview = {}

SchoolPreview.Pause = 3.5 -- seconds between casts
SchoolPreview.Counts = table.freeze({ Flame = 18, Crystal = 22, Bolt = 8, Leaf = 14, Wind = 8, Rune = 12 })

local function hex(s: string): Color3
	return Color3.fromHex(s)
end

local function colorsOf(school: string): Colors
	local t = CardTheme.get(school)
	return { deep = hex(t.deep), main = hex(t.main), glow = hex(t.glow), dark = hex(t.dark) }
end

local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end

function SchoolPreview.new(parent: Instance): Preview
	local root = Instance.new("Frame")
	root.Name = "SchoolPreview"
	root.ClipsDescendants = true
	root.BackgroundColor3 = Color3.new(1, 1, 1)
	root.BorderSizePixel = 0
	root.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = root
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Parent = root
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = root
	local function layer(name: string, z: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.BackgroundTransparency = 1
		f.Size = UDim2.fromScale(1, 1)
		f.ZIndex = z
		f.Parent = root
		return f
	end
	local ambience = layer("Ambience", 1)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Wizard"
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.ZIndex = 2
	viewport.LightDirection = Vector3.new(-1, -1.2, 0.6)
	viewport.Parent = root
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(0.4, 3, -12.5), Vector3.new(-0.5, 2.6, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local overlay = layer("Glyph", 3)
	local black = Color3.new(0, 0, 0)
	return {
		root = root,
		gradient = gradient,
		stroke = stroke,
		ambience = ambience,
		viewport = viewport,
		world = world,
		camera = camera,
		overlay = overlay,
		model = nil,
		joints = {},
		school = nil,
		ornament = "Rune",
		particles = {},
		clouds = {},
		bolt = {},
		boltAt = 0,
		boltOff = 0,
		sigil = nil,
		sigilSize = 0,
		castAt = 0,
		cast = nil,
		shown = { deep = black, main = black, glow = black, dark = black },
		target = { deep = black, main = black, glow = black, dark = black },
		last = os.clock(),
		size = Vector2.zero,
		reduce = false,
	}
end

-- The player's avatar, copied once (none yet: the preview shows without a wizard).
local function ensureModel(p: Preview)
	if p.model then
		return
	end
	local player = Players.LocalPlayer
	local character = player and player.Character
	if not character then
		return
	end
	local was = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = was
	if not copy then
		return
	end
	-- The avatar's own idle animation (from its Animate script, which goes), so the wizard breathes between casts.
	local idle: Animation? = nil
	local animate = copy:FindFirstChild("Animate")
	local idleSet = animate and animate:FindFirstChild("idle")
	if idleSet then
		for _, a in idleSet:GetChildren() do
			if a:IsA("Animation") then
				idle = a:Clone()
				break
			end
		end
	end
	for _, d in copy:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("ForceField") or d:IsA("IKControl") then
			d:Destroy()
		elseif d:IsA("AnimationConstraint") or d:IsA("RigidConstraint") then
			-- Newer avatars hold together with physics constraints, which a ViewportFrame doesn't solve (the copy fell
			-- apart): the same joints as Motor6Ds (that animations and GlyphCasting move) and welds.
			local a0, a1 = d.Attachment0, d.Attachment1
			local p0, p1 = a0 and a0.Parent, a1 and a1.Parent
			if a0 and a1 and p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				local j = Instance.new(if d:IsA("AnimationConstraint") then "Motor6D" else "Weld") :: JointInstance
				j.Name = d.Name
				j.Part0, j.Part1 = p0, p1
				j.C0, j.C1 = a0.CFrame, a1.CFrame
				j.Parent = p1
			end
			d:Destroy()
		elseif d:IsA("BallSocketConstraint") then
			d:Destroy()
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (humanoid and root) then
		copy:Destroy()
		return
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	root.Anchored = true
	local y = humanoid.HipHeight + root.Size.Y / 2
	copy:PivotTo(CFrame.lookAt(Vector3.new(0, y, 0), Vector3.new(-0.75, y, -1)))
	copy.Parent = p.world
	p.model = copy
	-- Framed by its size (avatars differ a lot, hats included), standing right of center, with the glyph on the left.
	local box, extent = copy:GetBoundingBox()
	local h = math.max(extent.Y, 4)
	local at = Vector3.new(0.2 * h, box.Position.Y, 0)
	local distance = 0.62 * h / math.tan(math.rad(p.camera.FieldOfView / 2))
	p.camera.CFrame = CFrame.lookAt(at + Vector3.new(0.04 * h, 0.06 * h, -distance), at)
	for _, d in copy:GetDescendants() do
		if d:IsA("Motor6D") then
			table.insert(p.joints, d)
		end
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if idle and animator then
		local ok, track = pcall(animator.LoadAnimation, animator, idle)
		if ok and track then
			track.Looped = true
			track:Play(0)
		end
	end
end

local function clearAmbience(p: Preview)
	for _, part in p.particles do
		part.f:Destroy()
	end
	for _, f in p.clouds do
		f:Destroy()
	end
	for _, f in p.bolt do
		f:Destroy()
	end
	p.particles, p.clouds, p.bolt = {}, {}, {}
end

local function stopCast(p: Preview)
	if p.cast and p.cast.holder then
		p.cast.holder:Destroy() -- GlyphCasting sees it gone and puts the arm back
	end
	p.cast = nil
end

local function placeSigil(p: Preview)
	if not p.sigil or not p.school then
		return
	end
	local size = math.floor(math.min(p.size.X, p.size.Y) * 0.4)
	if size ~= p.sigilSize then
		p.sigil.holder:Destroy()
		p.sigil = GlyphSigil.build(p.overlay, p.school, size, math.max(2, size / 45), p.target.glow, p.target.main)
		p.sigilSize = size
	end
	local holder = (p.sigil :: GlyphSigil.Sigil).holder
	holder.Position = UDim2.fromOffset(math.floor(p.size.X * 0.06), math.floor(p.size.Y * 0.12))
end

-- Show a school: colors blend over, the ambience and glyph change, and the wizard casts soon.
function SchoolPreview.setSchool(p: Preview, school: string, now: number)
	if p.school == school then
		return
	end
	local first = p.school == nil
	p.school = school
	p.target = colorsOf(school)
	if first then
		p.shown = table.clone(p.target)
	end
	p.ornament = CardTheme.get(school).ornament
	clearAmbience(p)
	stopCast(p)
	if p.sigil then
		p.sigil.holder:Destroy()
	end
	p.sigil = GlyphSigil.build(p.overlay, school, 10, 2, p.target.glow, p.target.main)
	p.sigilSize = 0
	placeSigil(p)
	p.castAt = now + 0.6
end

local function spawn(p: Preview, w: number, h: number): Particle
	local kind = p.ornament
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	local part: Particle = {
		f = f,
		x = rand(0.05, 0.95) * w,
		y = h + 6,
		vx = rand(-8, 8),
		vy = -rand(35, 70),
		age = 0,
		life = rand(1.6, 2.8),
		size = rand(3, 6),
		spin = 0,
		wave = rand(0, 6.28),
	}
	local color = p.target.glow
	local fw, fh = part.size, part.size
	if kind == "Crystal" then
		local shard = math.random() < 0.2
		part.y, part.vx, part.vy = -6, rand(-6, 6), rand(14, 30)
		part.life = (h + 12) / part.vy
		part.size = if shard then rand(7, 10) else rand(2, 4)
		part.spin = if shard then rand(-40, 40) else 0
		fw, fh = part.size, part.size
		color = if shard then p.target.glow else Color3.new(1, 1, 1)
		if shard then
			c.CornerRadius = UDim.new(0, 1)
			f.Rotation = 45
		end
	elseif kind == "Leaf" then
		local bloom = math.random() < 0.25
		if bloom then
			part.y, part.vx, part.vy = rand(0.7, 0.95) * h, 0, 0
			part.life, part.size = rand(1.5, 2.5), rand(5, 9)
			fw, fh = part.size, part.size
			color = p.target.glow
		else
			part.x, part.y = rand(-0.1, 0.8) * w, -8
			part.vx, part.vy = rand(10, 25), rand(18, 32)
			part.life = (h + 16) / part.vy
			part.size, part.spin = rand(7, 10), rand(-90, 90)
			fw, fh = part.size, part.size * 0.5
			color = p.target.main
		end
	elseif kind == "Wind" then
		part.x, part.y = -60, rand(0.15, 0.85) * h
		part.vx, part.vy = rand(70, 120), 0
		part.life = (w + 120) / part.vx
		part.size = rand(40, 90)
		fw, fh = part.size, 2
		color = p.target.glow
	elseif kind == "Bolt" then
		part.y, part.vy = rand(0.2, 0.9) * h, -rand(6, 14)
		part.life, part.size = rand(0.8, 1.6), rand(2, 4)
		fw, fh = part.size, part.size
	elseif kind == "Rune" then
		part.vy = -rand(12, 24)
		part.life = rand(2.5, 4)
	end
	f.Size = UDim2.fromOffset(fw, fh)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1
	f.Parent = p.ambience
	return part
end

local function stepAmbience(p: Preview, now: number, dt: number)
	local w, h = p.size.X, p.size.Y
	if w <= 0 or h <= 0 then
		return
	end
	local want = SchoolPreview.Counts[p.ornament] or 10
	while #p.particles < want do
		local part = spawn(p, w, h)
		if p.reduce then
			part.age = part.life * 0.5 -- placed mid-life, and left there
			part.x, part.y = rand(0.05, 0.95) * w, rand(0.05, 0.95) * h
		else
			part.age = rand(0, part.life) -- the first frame isn't a burst
			part.x += part.vx * part.age
			part.y += part.vy * part.age
		end
		table.insert(p.particles, part)
	end
	for i = #p.particles, 1, -1 do
		local part = p.particles[i]
		if not p.reduce then
			part.age += dt
			part.x += part.vx * dt
			part.y += part.vy * dt
		end
		if part.age >= part.life then
			part.f:Destroy()
			table.remove(p.particles, i)
			continue
		end
		local k = part.age / part.life
		local x, y = part.x, part.y
		if p.ornament == "Flame" or p.ornament == "Rune" then
			x += math.sin(part.wave + part.age * 3) * 6
		elseif p.ornament == "Wind" then
			local a = 10
			y += math.sin(part.wave + x * 0.03) * a
			part.f.Rotation = math.deg(math.atan(a * 0.03 * math.cos(part.wave + x * 0.03)))
		elseif p.ornament == "Leaf" and part.vy > 0 then
			x += math.sin(part.wave + part.age * 2) * 10
		end
		if part.spin ~= 0 and not p.reduce then
			part.f.Rotation += part.spin * dt
		end
		if p.ornament == "Leaf" and part.vy == 0 then
			local grow = math.sin(math.pi * k)
			part.f.Size = UDim2.fromOffset(part.size * grow, part.size * grow)
		end
		part.f.Position = UDim2.fromOffset(x, y)
		local peak = if p.ornament == "Wind" then 0.55 else 0.8
		part.f.BackgroundTransparency = 1 - peak * math.sin(math.pi * k)
	end

	-- Tempest: storm clouds drift along the top, and lightning flashes now and then.
	if p.ornament == "Bolt" then
		if #p.clouds == 0 then
			for i = 1, 3 do
				local cloud = Instance.new("Frame")
				cloud.BorderSizePixel = 0
				cloud.BackgroundColor3 = p.target.dark
				cloud.BackgroundTransparency = 0.25
				cloud.Size = UDim2.fromOffset(w * 0.55, h * 0.14)
				cloud.Position = UDim2.fromOffset((i - 1.5) * w * 0.4, h * 0.02 + (i % 2) * h * 0.05)
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0.5, 0)
				c.Parent = cloud
				cloud.Parent = p.ambience
				table.insert(p.clouds, cloud)
			end
		end
		if not p.reduce then
			for _, cloud in p.clouds do
				local x = cloud.Position.X.Offset + 8 * dt
				cloud.Position = UDim2.fromOffset(if x > w then -w * 0.55 else x, cloud.Position.Y.Offset)
			end
			if now >= p.boltAt then
				for _, f in p.bolt do
					f:Destroy()
				end
				p.bolt = {}
				local x = rand(0.2, 0.8) * w
				local a = Vector2.new(x, h * 0.12)
				for _ = 1, 5 do
					local b = Vector2.new(a.X + rand(-0.06, 0.06) * w, a.Y + h * 0.09)
					table.insert(p.bolt, GlyphSigil.line(p.ambience, a, b, 2, p.target.glow, 0))
					a = b
				end
				p.boltAt = now + rand(1.6, 3.2)
				p.boltOff = now + 0.18
			elseif now >= p.boltOff and #p.bolt > 0 then
				for _, f in p.bolt do
					f:Destroy()
				end
				p.bolt = {}
			end
		end
	end
end

local function stepCast(p: Preview, now: number)
	local sigil = p.sigil
	if not sigil or not p.school then
		return
	end
	if p.reduce then
		stopCast(p)
		GlyphSigil.reveal(sigil, 1, 0.2)
		return
	end
	if not p.cast and now >= p.castAt then
		ensureModel(p)
		local phases = Glyphs.phases(p.school, 1)
		local holder: Instance? = nil
		local model = p.model
		if model then
			local pivot = model:GetPivot()
			local ok, made = pcall(GlyphCasting.cast, {
				character = model,
				frame = pivot + Vector3.new(0, 1, 0),
				school = p.school,
				team = "Players",
				tier = 1,
				drawSeconds = phases.draw,
				duration = phases.draw + phases.release + phases.recovery,
				folder = p.world,
			})
			holder = if ok then made else nil
		end
		p.cast = { start = now, phases = phases, holder = holder }
	end
	local cast = p.cast
	if not cast then
		GlyphSigil.reveal(sigil, 0, 1)
		return
	end
	local ph = cast.phases
	local t = now - cast.start
	local done = ph.draw + ph.release + ph.recovery
	if t >= done then
		stopCast(p)
		p.castAt = now + SchoolPreview.Pause
		GlyphSigil.reveal(sigil, 0, 1)
		return
	end
	local fraction = math.clamp((t - ph.anticipation) / math.max(ph.trace, 0.01), 0, 1)
	local fade = math.clamp((t - ph.draw) / math.max(ph.release + ph.recovery, 0.01), 0, 1)
	GlyphSigil.reveal(sigil, fraction, fade)
end

-- Every frame while the screen is open.
function SchoolPreview.step(p: Preview, now: number, reduce: boolean)
	local dt = math.clamp(now - p.last, 0, 0.1)
	p.last = now
	if reduce ~= p.reduce then
		p.reduce = reduce
		clearAmbience(p)
	end
	local size = p.root.AbsoluteSize
	if size ~= p.size then
		p.size = size
		clearAmbience(p)
		placeSigil(p)
	end
	ensureModel(p)
	for _, j in p.joints do
		j.Transform = CFrame.identity
	end
	-- Colors blend toward the school's (at once with reduce motion).
	local k = if reduce then 1 else 1 - math.exp(-8 * dt)
	local s, t = p.shown, p.target
	s.deep, s.main, s.glow, s.dark =
		s.deep:Lerp(t.deep, k), s.main:Lerp(t.main, k), s.glow:Lerp(t.glow, k), s.dark:Lerp(t.dark, k)
	p.gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, s.dark),
		ColorSequenceKeypoint.new(0.55, s.deep),
		ColorSequenceKeypoint.new(1, s.main:Lerp(s.deep, 0.55)),
	})
	p.stroke.Color = s.main
	p.viewport.Ambient = s.deep:Lerp(Color3.new(1, 1, 1), 0.3)
	p.viewport.LightColor = s.glow
	stepAmbience(p, now, dt)
	stepCast(p, now)
end

function SchoolPreview.destroy(p: Preview)
	stopCast(p)
	p.root:Destroy() -- the model, its cast, the glyph and every particle
	p.model, p.sigil, p.joints = nil, nil, {}
	p.particles, p.clouds, p.bolt = {}, {}, {}
end

return table.freeze(SchoolPreview)
