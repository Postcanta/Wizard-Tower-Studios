--!strict
-- Looks for the G29 statuses and heals (A31). Owner: A.
-- Built from plain parts and particles in code (Roblox's default particle texture), so no Studio template or asset
-- id is needed. Two kinds of look:
--   aura: lasts while the status does (ArenaView keeps it in sync with the snapshot).
--   burst: plays once when the status lands, when a frozen participant loses its turn, or when someone is healed.
-- Every look is placed from the participant's dais top (`ground`) and sized from `height`, the aim height above it
-- (3 for players, 4 for enemies), so bigger enemy figures get bigger rings.

local TweenService = game:GetService("TweenService")

local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")

local StatusVisuals = {}

-- Part budget per look (tested against ArenaView's performance table by eye; keep these small).
StatusVisuals.FreezeShards = 6
StatusVisuals.RingTicks = 10
StatusVisuals.SpiralMotes = 12
StatusVisuals.HealMotes = 14

local function tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	local info = TweenInfo.new(math.max(seconds, 0.01), style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out)
	TweenService:Create(instance, info, goal):Play()
end

local function newPart(model: Model, name: string, color: string, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material or Enum.Material.Neon
	part.Color = Palette.color(color)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function holderAt(model: Model, at: Vector3): Part
	local holder = newPart(model, "Holder", "Mist")
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(at)
	model.PrimaryPart = holder
	return holder
end

local function light(parent: Instance, color: string, brightness: number, range: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = Palette.color(color)
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = parent
	return l
end

type EmitterSpec = {
	from: string,
	to: string,
	rate: number,
	life: NumberRange,
	speed: NumberRange,
	size: number,
	accel: Vector3?,
	spread: number?,
	shape: Enum.ParticleEmitterShape?,
}

local function emitter(parent: Instance, spec: EmitterSpec): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(Palette.color(spec.from), Palette.color(spec.to))
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = spec.rate
	e.Lifetime = spec.life
	e.Speed = spec.speed
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, spec.size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Acceleration = spec.accel or Vector3.zero
	e.SpreadAngle = Vector2.new(spec.spread or 15, spec.spread or 15)
	e.EmissionDirection = Enum.NormalId.Top
	if spec.shape then
		e.Shape = spec.shape
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	end
	e.Parent = parent
	return e
end

-- A flat ring of short glowing ticks on the ground.
local function ring(model: Model, ground: Vector3, radius: number, color: string, count: number, spin: number): { Part }
	local ticks = {}
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + spin
		local tick = newPart(model, `Tick{i}`, color)
		tick.Size = Vector3.new(0.26, 0.1, radius * 0.42)
		local at = ground + Vector3.new(math.cos(angle) * radius, 0.06, math.sin(angle) * radius)
		-- Each tick lies along the ring (tangent), like a dashed circle.
		tick.CFrame = CFrame.lookAt(at, at + Vector3.new(-math.sin(angle), 0, math.cos(angle)))
		table.insert(ticks, tick)
	end
	return ticks
end

-- An ice shard leaning out from the target's feet. Returns its full-size CFrame and size.
-- `outward` 1 leans the shard away from the target (an eruption); -0.5 leans it gently in (a cage of ice).
local function shardFrame(
	ground: Vector3,
	i: number,
	count: number,
	radius: number,
	length: number,
	outward: number
): (CFrame, Vector3)
	local angle = (i / count) * math.pi * 2 + (i % 2) * 0.35
	local base = CFrame.new(ground + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius))
		* CFrame.Angles(0, -angle, 0)
	local lean = math.rad(if i % 2 == 0 then 14 else 24) * outward
	local h = length * (if i % 3 == 0 then 1 else 0.72)
	local size = Vector3.new(0.75, h, 0.75)
	return base * CFrame.Angles(0, 0, -lean) * CFrame.new(0, h / 2 - 0.2, 0) * CFrame.Angles(0, math.rad(45), 0), size
end

-- An upright triangle sigil (Static Hex), flat on the ground.
local function sigil(model: Model, ground: Vector3, radius: number, color: string, spin: number): { Part }
	local bars = {}
	local side = radius * math.sqrt(3)
	for i = 1, 3 do
		local a = spin + (i / 3) * math.pi * 2
		local b = spin + ((i + 1) / 3) * math.pi * 2
		local p1 = ground + Vector3.new(math.cos(a) * radius, 0.07, math.sin(a) * radius)
		local p2 = ground + Vector3.new(math.cos(b) * radius, 0.07, math.sin(b) * radius)
		local bar = newPart(model, `Bar{i}`, color)
		bar.Size = Vector3.new(0.32, 0.1, side)
		bar.CFrame = CFrame.lookAt((p1 + p2) / 2, p2)
		table.insert(bars, bar)
	end
	return bars
end

-- Lasting looks. Kinds: "Freeze", "Charm", "Weakness", "Mark" (G36), "Taunt" (G37), "Reflect" (G38), "Regen" (G41). Unknown kinds give nil.
function StatusVisuals.aura(kind: string, ground: Vector3, height: number): Model?
	local f = height / 3
	local model = Instance.new("Model")
	model.Name = `Aura{kind}`
	local holder = holderAt(model, ground)
	if kind == "Freeze" then
		-- Ice shards close around the target's legs, with cold mist and a pale light.
		for i = 1, StatusVisuals.FreezeShards do
			local frame, size = shardFrame(ground, i, StatusVisuals.FreezeShards, 1.35 * f, 3.4 * f, -0.5)
			local shard = newPart(model, `Shard{i}`, "GlacierGlow", Enum.Material.Glass)
			shard.Transparency = 0.35
			shard.Reflectance = 0.15
			-- Grows up out of the dais.
			shard.Size = Vector3.new(size.X, 0.1, size.Z)
			shard.CFrame = frame * CFrame.new(0, -size.Y / 2, 0)
			tween(shard, 0.35, { Size = size, CFrame = frame }, Enum.EasingStyle.Back)
		end
		local frost = newPart(model, "Frost", "GlacierGlow")
		frost.Shape = Enum.PartType.Cylinder
		frost.Size = Vector3.new(0.06, 3.6 * f, 3.6 * f)
		frost.CFrame = CFrame.new(ground + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
		frost.Transparency = 0.6
		emitter(holder, {
			from = "GlacierGlow",
			to = "Glacier",
			rate = 6,
			life = NumberRange.new(1.2, 2),
			speed = NumberRange.new(0.3, 0.8),
			size = 0.6 * f,
			spread = 60,
		})
		light(holder, "Glacier", 1.5, 10 * f)
	elseif kind == "Charm" then
		-- Stoke: a ring of embers at the feet and sparks rising, with a slow warm pulse.
		ring(model, ground, 1.9 * f, "Ember", StatusVisuals.RingTicks, 0)
		local base = newPart(model, "Base", "Ember")
		base.Transparency = 1
		base.Size = Vector3.new(3.4 * f, 0.1, 3.4 * f)
		base.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0))
		emitter(base, {
			from = "EmberGlow",
			to = "Ember",
			rate = 18,
			life = NumberRange.new(1, 1.6),
			speed = NumberRange.new(2, 3.5),
			size = 0.35,
			spread = 10,
			shape = Enum.ParticleEmitterShape.Disc,
		}).ShapeStyle =
			Enum.ParticleEmitterShapeStyle.Surface
		local l = light(holder, "Ember", 1, 9 * f)
		TweenService:Create(l, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			Brightness = 2.4,
		}):Play()
	elseif kind == "Weakness" then
		-- Static Hex: a violet triangle under the target and sparks drifting down on it.
		sigil(model, ground, 1.8 * f, "Tempest", math.rad(90))
		local above = newPart(model, "Above", "Tempest")
		above.Transparency = 1
		above.Size = Vector3.new(1.6 * f, 0.1, 1.6 * f)
		above.CFrame = CFrame.new(ground + Vector3.new(0, height * 2.1, 0))
		local sparks = emitter(above, {
			from = "TempestGlow",
			to = "Tempest",
			rate = 14,
			life = NumberRange.new(0.8, 1.3),
			speed = NumberRange.new(0.5, 1),
			size = 0.25,
			accel = Vector3.new(0, -6, 0),
			spread = 30,
		})
		sparks.EmissionDirection = Enum.NormalId.Bottom
		light(holder, "Tempest", 1.2, 8 * f)
	elseif kind == "Mark" then
		-- G36 Wildfire Mark: a burning diamond turns over the target's head, and four brackets on the ground aim in.
		local diamond = newPart(model, "Diamond", "Burn")
		diamond.Size = Vector3.new(0.7, 0.7, 0.7) * f
		local top = ground + Vector3.new(0, height * 2.2, 0)
		diamond.CFrame = CFrame.new(top) * CFrame.Angles(math.rad(45), 0, math.rad(45))
		TweenService:Create(
			diamond,
			TweenInfo.new(1.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
			{ CFrame = CFrame.new(top) * CFrame.Angles(math.rad(45), math.rad(180), math.rad(45)) }
		):Play()
		for i = 1, 4 do
			local angle = (i / 4) * math.pi * 2 + math.rad(45)
			local at = ground + Vector3.new(math.cos(angle) * 2.1 * f, 0.07, math.sin(angle) * 2.1 * f)
			local bracket = newPart(model, `Bracket{i}`, "Ember")
			bracket.Size = Vector3.new(0.3, 0.1, 0.9 * f)
			bracket.CFrame = CFrame.lookAt(at, ground + Vector3.new(0, 0.07, 0))
		end
		emitter(diamond, {
			from = "EmberGlow",
			to = "Burn",
			rate = 8,
			life = NumberRange.new(0.5, 0.9),
			speed = NumberRange.new(0.5, 1.2),
			size = 0.3,
			spread = 180,
		})
		light(holder, "Ember", 0.8, 7 * f)
	elseif kind == "Taunt" then
		-- G37 Frozen Guard: a crown of ice spikes turns slowly over the taunter's head, under a cold glow.
		local top = ground + Vector3.new(0, height * 1.95, 0)
		local crown = newPart(model, "Crown", "Glacier")
		crown.Transparency = 1
		crown.Size = Vector3.new(0.2, 0.2, 0.2)
		crown.CFrame = CFrame.new(top)
		local spikes = {}
		for i = 1, 6 do
			local angle = (i / 6) * math.pi * 2
			local spike =
				newPart(model, `Spike{i}`, if i % 2 == 0 then "Glacier" else "GlacierGlow", Enum.Material.Glass)
			spike.Transparency = 0.2
			spike.Size = Vector3.new(0.25, if i % 2 == 0 then 0.9 else 0.6, 0.25) * f
			table.insert(spikes, { part = spike, angle = angle })
		end
		local spin = Instance.new("NumberValue")
		spin.Parent = crown
		local function place()
			for _, s in spikes do
				local a = s.angle + spin.Value
				local at = top + Vector3.new(math.cos(a) * 0.9 * f, s.part.Size.Y / 2, math.sin(a) * 0.9 * f)
				s.part.CFrame = CFrame.new(at) * CFrame.Angles(0, -a, 0)
			end
		end
		place()
		spin.Changed:Connect(place)
		TweenService:Create(
			spin,
			TweenInfo.new(4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
			{ Value = math.pi * 2 }
		):Play()
		local l = light(holder, "GlacierGlow", 1, 9 * f)
		TweenService:Create(l, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			Brightness = 2,
		}):Play()
	elseif kind == "Reflect" then
		-- G38 Mirror Ice: three upright panes of mirrored ice circle the ally slowly at chest height.
		local center = ground + Vector3.new(0, height * 0.75, 0)
		local panes = {}
		for i = 1, 3 do
			local pane = newPart(model, `Pane{i}`, "GlacierGlow", Enum.Material.Glass)
			pane.Transparency = 0.35
			pane.Reflectance = 0.6
			pane.Size = Vector3.new(1.1, 1.6, 0.1) * f
			table.insert(panes, { part = pane, angle = (i / 3) * math.pi * 2 })
		end
		local spin = Instance.new("NumberValue")
		spin.Parent = holder
		local function place()
			for _, s in panes do
				local a = s.angle + spin.Value
				local at = center + Vector3.new(math.cos(a) * 2 * f, 0, math.sin(a) * 2 * f)
				s.part.CFrame = CFrame.lookAt(at, Vector3.new(center.X, at.Y, center.Z)) -- facing out, away from the ally
					* CFrame.Angles(0, math.pi, 0)
			end
		end
		place()
		spin.Changed:Connect(place)
		TweenService:Create(
			spin,
			TweenInfo.new(6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
			{ Value = math.pi * 2 }
		):Play()
		light(holder, "GlacierGlow", 0.8, 8 * f)
	elseif kind == "Regen" then
		-- G41 Kindled Heart: a warm glow at the ally's chest, with a few green-gold motes drifting up around them.
		local heart = newPart(model, "Heart", "EmberGlow")
		heart.Shape = Enum.PartType.Ball
		heart.Transparency = 0.3
		heart.Size = Vector3.new(0.5, 0.5, 0.5) * f
		heart.CFrame = CFrame.new(ground + Vector3.new(0, height * 0.9, 0))
		TweenService:Create(
			heart,
			TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = Vector3.new(0.75, 0.75, 0.75) * f, Transparency = 0.5 }
		):Play()
		local base = newPart(model, "Base", "Health")
		base.Transparency = 1
		base.Size = Vector3.new(2.6 * f, 0.1, 2.6 * f)
		base.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0))
		emitter(base, {
			from = "Health",
			to = "EmberGlow",
			rate = 5,
			life = NumberRange.new(1.4, 2.2),
			speed = NumberRange.new(1, 1.8),
			size = 0.25,
			spread = 10,
			shape = Enum.ParticleEmitterShape.Disc,
		}).ShapeStyle =
			Enum.ParticleEmitterShapeStyle.Surface
		local l = light(holder, "EmberGlow", 0.8, 7 * f)
		TweenService:Create(l, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			Brightness = 1.6,
		}):Play()
	elseif kind == "Bond" then
		-- P5 Life Bond: a ring of emerald vine leaves slowly circles the ally's waist, with a soft green light.
		local count = 6
		local center = ground + Vector3.new(0, height * 0.55, 0)
		local spin = Instance.new("NumberValue")
		spin.Parent = model
		local leaves = {}
		for i = 1, count do
			local leaf = newPart(model, `Leaf{i}`, if i % 2 == 0 then "Verdant" else "VerdantGlow")
			leaf.Size = Vector3.new(0.12, 0.35, 0.6) * f
			leaf.Transparency = 0.2
			table.insert(leaves, { part = leaf, angle = (i / count) * math.pi * 2 })
		end
		local function place()
			for _, entry in leaves do
				local a = entry.angle + spin.Value
				local at = center + Vector3.new(math.cos(a), 0, math.sin(a)) * 1.3 * f
				entry.part.CFrame = CFrame.lookAt(at, center) * CFrame.Angles(0, math.rad(90), 0)
			end
		end
		place()
		spin.Changed:Connect(place)
		TweenService:Create(
			spin,
			TweenInfo.new(5, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
			{ Value = math.pi * 2 }
		):Play()
		light(holder, "Verdant", 0.7, 7 * f)
	else
		model:Destroy()
		return nil
	end
	return model
end

export type BurstOptions = {
	resisted: boolean?, -- a freeze that didn't take: the ice cracks and falls apart
	pulse: boolean?, -- a frozen participant loses its turn: the ice shivers
}

-- One-off looks. Kinds: "Freeze", "Charm", "Weakness", "Dispel" (G35), "Mark" (G36), "Taunt" (G37), "Reflect" (G38), "Energy" (G39), "Shatter" (G40), "Regen" (G41), "Interrupt" (G43), "Revive" (G44), "Heal". Destroy the model after `seconds` + 1 (the caller
-- tracks it).
function StatusVisuals.burst(
	kind: string,
	ground: Vector3,
	height: number,
	seconds: number,
	options: BurstOptions?
): Model?
	local f = height / 3
	local resisted = options ~= nil and options.resisted == true
	local pulse = options ~= nil and options.pulse == true
	local model = Instance.new("Model")
	model.Name = `Burst{kind}`
	local holder = holderAt(model, ground + Vector3.new(0, height * 0.5, 0))

	if kind == "Freeze" then
		local color = if resisted then "Mist" else "GlacierGlow"
		local count = if pulse then 4 else 8
		local reach = if resisted then 0.45 elseif pulse then 0.5 else 1
		-- Spikes erupt from the ground around the target, then shatter.
		for i = 1, count do
			local frame, size = shardFrame(ground, i, count, 2.1 * f, 2.4 * f * reach, 1)
			local spike = newPart(model, `Spike{i}`, color, Enum.Material.Glass)
			spike.Transparency = 0.25
			spike.Size = Vector3.new(size.X * 0.7, 0.1, size.Z * 0.7)
			spike.CFrame = frame * CFrame.new(0, -size.Y / 2, 0)
			tween(
				spike,
				seconds * 0.3,
				{ Size = Vector3.new(size.X * 0.7, size.Y, size.Z * 0.7), CFrame = frame },
				Enum.EasingStyle.Back
			)
			task.delay(seconds * 0.55, function()
				if spike.Parent then
					tween(spike, seconds * 0.45, { Transparency = 1, Size = spike.Size * 0.6 })
				end
			end)
		end
		local chips = emitter(holder, {
			from = color,
			to = if resisted then "Mist" else "Glacier",
			rate = 0,
			life = NumberRange.new(0.5, 0.9),
			speed = NumberRange.new(4, 8),
			size = 0.35,
			accel = Vector3.new(0, -25, 0),
			spread = 180,
		})
		chips:Emit(if resisted then 10 elseif pulse then 8 else 24)
		local l = light(holder, "Glacier", if resisted then 1 else 3, 12 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Charm" then
		-- Embers spiral up around the ally and gather above its head.
		local top = ground + Vector3.new(0, height * 1.9, 0)
		for i = 1, StatusVisuals.SpiralMotes do
			local angle = (i / StatusVisuals.SpiralMotes) * math.pi * 2
			local mote = newPart(model, `Mote{i}`, if i % 2 == 0 then "Ember" else "EmberGlow")
			mote.Shape = Enum.PartType.Ball
			mote.Size = Vector3.new(0.4, 0.4, 0.4)
			mote.Position = ground + Vector3.new(math.cos(angle) * 2 * f, 0.3, math.sin(angle) * 2 * f)
			local turn = angle + math.pi * 0.75
			local mid = ground + Vector3.new(math.cos(turn) * 1.3 * f, height * 1.1, math.sin(turn) * 1.3 * f)
			local delay = (i % 4) * 0.04
			task.delay(delay, function()
				tween(mote, seconds * 0.45, { Position = mid }, Enum.EasingStyle.Sine)
				task.wait(seconds * 0.45)
				if mote.Parent then
					tween(
						mote,
						seconds * 0.35,
						{ Position = top, Size = Vector3.new(0.15, 0.15, 0.15), Transparency = 1 }
					)
				end
			end)
		end
		local l = light(holder, "Ember", 3, 12 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Weakness" then
		-- A violet ring drops from above and slams down onto the target, throwing sparks.
		local disc = newPart(model, "Disc", "Tempest")
		disc.Shape = Enum.PartType.Cylinder
		disc.Transparency = 0.35
		disc.Size = Vector3.new(0.12, 1.2 * f, 1.2 * f)
		disc.CFrame = CFrame.new(ground + Vector3.new(0, height * 2.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		local land = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
		tween(
			disc,
			seconds * 0.3,
			{ CFrame = land, Size = Vector3.new(0.12, 4.4 * f, 4.4 * f) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.delay(seconds * 0.3, function()
			if disc.Parent then
				tween(disc, seconds * 0.7, { Transparency = 1, Size = Vector3.new(0.12, 5.4 * f, 5.4 * f) })
			end
		end)
		local sparks = emitter(holder, {
			from = "TempestGlow",
			to = "Tempest",
			rate = 0,
			life = NumberRange.new(0.4, 0.8),
			speed = NumberRange.new(6, 11),
			size = 0.3,
			accel = Vector3.new(0, -15, 0),
			spread = 80,
		})
		task.delay(seconds * 0.3, function()
			if sparks.Parent then
				sparks:Emit(26)
			end
		end)
		local l = light(holder, "Tempest", 0, 12 * f)
		task.delay(seconds * 0.3, function()
			l.Brightness = 3
			tween(l, seconds * 0.7, { Brightness = 0 })
		end)
	elseif kind == "Dispel" then
		-- G35: a violet shell flashes around the target and bursts into shards that fly out and fall.
		local shell = newPart(model, "Shell", "TempestGlow", Enum.Material.ForceField)
		shell.Shape = Enum.PartType.Ball
		shell.Size = Vector3.new(4.2, 4.2, 4.2) * f
		shell.CFrame = CFrame.new(ground + Vector3.new(0, height * 0.6, 0))
		tween(shell, seconds * 0.25, { Size = shell.Size * 1.25, Transparency = 1 })
		for i = 1, 8 do
			local angle = (i / 8) * math.pi * 2
			local shard =
				newPart(model, `Shard{i}`, if i % 2 == 0 then "Tempest" else "TempestGlow", Enum.Material.Glass)
			shard.Size = Vector3.new(0.5, 0.9, 0.15) * f
			local from = ground + Vector3.new(math.cos(angle) * 1.6 * f, height * 0.6, math.sin(angle) * 1.6 * f)
			shard.CFrame = CFrame.lookAt(from, ground + Vector3.new(0, height * 0.6, 0))
			local out = from + Vector3.new(math.cos(angle) * 2.4 * f, -height * 0.5, math.sin(angle) * 2.4 * f)
			tween(shard, seconds * 0.8, {
				CFrame = CFrame.lookAt(out, out + Vector3.new(0, -1, 0)) * CFrame.Angles(math.rad(70), 0, 0),
				Transparency = 1,
			})
		end
		local l = light(holder, "Tempest", 3, 12 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Mark" then
		-- G36: placed, four brackets close in on the target; set off (pulse), the mark bursts into a flash of embers.
		if not pulse then
			for i = 1, 4 do
				local angle = (i / 4) * math.pi * 2 + math.rad(45)
				local function at(r: number): CFrame
					local p = ground + Vector3.new(math.cos(angle) * r, 0.08, math.sin(angle) * r)
					return CFrame.lookAt(p, ground + Vector3.new(0, 0.08, 0))
				end
				local bracket = newPart(model, `Bracket{i}`, "EmberGlow")
				bracket.Size = Vector3.new(0.35, 0.12, 1.1 * f)
				bracket.CFrame = at(4.5 * f)
				tween(bracket, seconds * 0.5, { CFrame = at(2.1 * f) }, Enum.EasingStyle.Back)
				task.delay(seconds * 0.6, function()
					if bracket.Parent then
						tween(bracket, seconds * 0.4, { Transparency = 1 })
					end
				end)
			end
		end
		local sparks = emitter(holder, {
			from = "EmberGlow",
			to = "Burn",
			rate = 0,
			life = NumberRange.new(0.4, 0.8),
			speed = NumberRange.new(5, 10),
			size = 0.35,
			accel = Vector3.new(0, -12, 0),
			spread = 180,
		})
		sparks:Emit(if pulse then 30 else 10)
		local l = light(holder, "Ember", if pulse then 4 else 2, 12 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Taunt" then
		-- G37: a cold shockwave rolls out from the taunter along the ground, calling the enemies' attention.
		for i = 1, 2 do
			local wave = newPart(model, `Wave{i}`, "GlacierGlow")
			wave.Shape = Enum.PartType.Cylinder
			wave.Transparency = 0.3
			wave.Size = Vector3.new(0.12, 1.5 * f, 1.5 * f)
			wave.CFrame = CFrame.new(ground + Vector3.new(0, 0.1 + i * 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
			task.delay((i - 1) * seconds * 0.25, function()
				if wave.Parent then
					tween(wave, seconds * 0.7, { Size = Vector3.new(0.12, 9 * f, 9 * f), Transparency = 1 })
				end
			end)
		end
		local mist = emitter(holder, {
			from = "GlacierGlow",
			to = "Glacier",
			rate = 0,
			life = NumberRange.new(0.5, 0.9),
			speed = NumberRange.new(6, 10),
			size = 0.4,
			spread = 90,
		})
		mist.EmissionDirection = Enum.NormalId.Top
		mist:Emit(20)
		local l = light(holder, "Glacier", 3, 14 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Reflect" then
		-- G38: placed, three mirror panes rise from the dais around the ally; sending a hit back (pulse), a bright pane
		-- flashes in front of them and glints of ice fly out.
		local center = ground + Vector3.new(0, height * 0.75, 0)
		if pulse then
			local flash = newPart(model, "Flash", "GlacierGlow", Enum.Material.Glass)
			flash.Reflectance = 0.8
			flash.Transparency = 0.1
			flash.Size = Vector3.new(2.4, 2.8, 0.12) * f
			flash.CFrame = CFrame.new(center)
			tween(flash, seconds * 0.6, { Size = flash.Size * 1.3, Transparency = 1 })
		else
			for i = 1, 3 do
				local a = (i / 3) * math.pi * 2
				local at = center + Vector3.new(math.cos(a) * 2 * f, 0, math.sin(a) * 2 * f)
				local frame = CFrame.lookAt(at, Vector3.new(center.X, at.Y, center.Z)) * CFrame.Angles(0, math.pi, 0)
				local pane = newPart(model, `Pane{i}`, "GlacierGlow", Enum.Material.Glass)
				pane.Reflectance = 0.6
				pane.Transparency = 0.35
				pane.Size = Vector3.new(1.1, 1.6, 0.1) * f
				pane.CFrame = frame - Vector3.new(0, height * 0.75, 0)
				tween(pane, seconds * 0.4, { CFrame = frame }, Enum.EasingStyle.Back)
				task.delay(seconds * 0.6, function()
					if pane.Parent then
						tween(pane, seconds * 0.4, { Transparency = 1 })
					end
				end)
			end
		end
		local glints = emitter(holder, {
			from = "GlacierGlow",
			to = "Glacier",
			rate = 0,
			life = NumberRange.new(0.3, 0.6),
			speed = NumberRange.new(8, 14),
			size = 0.25,
			spread = 180,
		})
		glints:Emit(if pulse then 24 else 10)
		local l = light(holder, "GlacierGlow", if pulse then 4 else 2, 12 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Energy" then
		-- G39 Storm Charge: violet sparks spiral in to the ally from a wide ring and vanish into them with a flash.
		local center = ground + Vector3.new(0, height * 0.6, 0)
		for i = 1, StatusVisuals.SpiralMotes do
			local angle = (i / StatusVisuals.SpiralMotes) * math.pi * 2
			local mote = newPart(model, `Mote{i}`, if i % 2 == 0 then "Tempest" else "TempestGlow")
			mote.Shape = Enum.PartType.Ball
			mote.Size = Vector3.new(0.35, 0.35, 0.35)
			mote.Position = ground + Vector3.new(math.cos(angle) * 3.2 * f, height * 1.4, math.sin(angle) * 3.2 * f)
			local turn = angle + math.pi * 0.6
			local mid = ground + Vector3.new(math.cos(turn) * 1.6 * f, height * 0.9, math.sin(turn) * 1.6 * f)
			task.delay((i % 4) * 0.03, function()
				tween(mote, seconds * 0.4, { Position = mid }, Enum.EasingStyle.Sine)
				task.wait(seconds * 0.4)
				if mote.Parent then
					tween(mote, seconds * 0.3, { Position = center, Size = Vector3.new(0.1, 0.1, 0.1) })
				end
			end)
		end
		local l = light(holder, "Tempest", 0, 12 * f)
		task.delay(seconds * 0.7, function()
			l.Brightness = 4
			tween(l, seconds * 0.3, { Brightness = 0 })
		end)
	elseif kind == "Shatter" then
		-- G40 Thermal Shatter: an ice shell closes over the flames, then bursts: shards fly out, embers scatter, steam rises.
		local center = ground + Vector3.new(0, height * 0.6, 0)
		local shell = newPart(model, "Shell", "GlacierGlow", Enum.Material.Glass)
		shell.Shape = Enum.PartType.Ball
		shell.Transparency = 0.4
		shell.Size = Vector3.new(6, 6, 6) * f
		shell.CFrame = CFrame.new(center)
		tween(
			shell,
			seconds * 0.3,
			{ Size = Vector3.new(3.6, 3.6, 3.6) * f, Transparency = 0.2 },
			Enum.EasingStyle.Quad
		)
		task.delay(seconds * 0.3, function()
			if not shell.Parent then
				return
			end
			shell.Transparency = 1
			for i = 1, 8 do
				local angle = (i / 8) * math.pi * 2
				local shard =
					newPart(model, `Shard{i}`, if i % 2 == 0 then "Glacier" else "GlacierGlow", Enum.Material.Glass)
				shard.Size = Vector3.new(0.45, 0.9, 0.15) * f
				local from = center + Vector3.new(math.cos(angle) * 1.4 * f, 0, math.sin(angle) * 1.4 * f)
				shard.CFrame = CFrame.lookAt(from, center)
				local out = from + Vector3.new(math.cos(angle) * 3 * f, -height * 0.4, math.sin(angle) * 3 * f)
				tween(shard, seconds * 0.6, {
					CFrame = CFrame.lookAt(out, out + Vector3.new(0, -1, 0)) * CFrame.Angles(math.rad(60), 0, 0),
					Transparency = 1,
				})
			end
			emitter(holder, {
				from = "EmberGlow",
				to = "Burn",
				rate = 0,
				life = NumberRange.new(0.4, 0.8),
				speed = NumberRange.new(7, 12),
				size = 0.35,
				accel = Vector3.new(0, -15, 0),
				spread = 180,
			}):Emit(20)
			local steam = emitter(holder, {
				from = "Mist",
				to = "GlacierGlow",
				rate = 0,
				life = NumberRange.new(0.8, 1.4),
				speed = NumberRange.new(1.5, 3),
				size = 1.2 * f,
				spread = 40,
			})
			steam.LightEmission = 0.2
			steam:Emit(12)
			local l = light(holder, "GlacierGlow", 4, 14 * f)
			tween(l, seconds * 0.7, { Brightness = 0 })
		end)
	elseif kind == "Regen" then
		-- G41: a ring of warm light rises from the dais and closes into a glow at the ally's chest.
		local halo = newPart(model, "Ring", "EmberGlow")
		halo.Shape = Enum.PartType.Cylinder
		halo.Transparency = 0.4
		halo.Size = Vector3.new(0.1, 4 * f, 4 * f)
		halo.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
		local chest = CFrame.new(ground + Vector3.new(0, height * 0.9, 0)) * CFrame.Angles(0, 0, math.rad(90))
		tween(halo, seconds * 0.7, { CFrame = chest, Size = Vector3.new(0.1, 0.6 * f, 0.6 * f), Transparency = 0.1 })
		task.delay(seconds * 0.7, function()
			if halo.Parent then
				tween(halo, seconds * 0.3, { Transparency = 1 })
			end
		end)
		local l = light(holder, "EmberGlow", 2.5, 10 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Bond" or kind == "Vitality" then
		-- P5. Bond placed: vines spiral up around the ally and close in. Bond sharing (pulse): a green flash.
		-- Vitality gained: leaves drift up from the dais into a bright glow; spent (pulse): the glow bursts outward.
		local color = if kind == "Bond" then "Verdant" else "VerdantGlow"
		if pulse then
			local flash = newPart(model, "Flash", color)
			flash.Shape = Enum.PartType.Ball
			flash.Transparency = 0.3
			flash.Size = Vector3.new(0.6, 0.6, 0.6) * f
			flash.CFrame = CFrame.new(ground + Vector3.new(0, height * 0.7, 0))
			tween(flash, seconds * 0.6, { Size = Vector3.new(3, 3, 3) * f, Transparency = 1 })
		else
			local base = newPart(model, "Base", color)
			base.Transparency = 1
			base.Size = Vector3.new(2.4 * f, 0.1, 2.4 * f)
			base.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0))
			emitter(base, {
				from = "Verdant",
				to = "VerdantGlow",
				rate = 0,
				life = NumberRange.new(0.6, 1),
				speed = NumberRange.new(2, 3.5),
				size = 0.3,
				spread = 15,
				shape = Enum.ParticleEmitterShape.Disc,
			}):Emit(if kind == "Bond" then 14 else 10)
		end
		local l = light(holder, color, 2.5, 10 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Momentum" or kind == "Evade" or kind == "Deflect" then
		-- P6 Zephyr (until its own art): a ring of wind closes round the target (Momentum gained, a ward placed);
		-- pulse (spent, or the ward takes a hit): the ring bursts outward with a gust of white motes.
		local gust = newPart(model, "Ring", if kind == "Momentum" then "ZephyrGlow" else "Zephyr")
		gust.Shape = Enum.PartType.Cylinder
		gust.Transparency = 0.45
		local chest = CFrame.new(ground + Vector3.new(0, height * 0.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
		gust.CFrame = chest
		if pulse then
			gust.Size = Vector3.new(0.1, 1.5 * f, 1.5 * f)
			tween(gust, seconds * 0.6, { Size = Vector3.new(0.1, 5 * f, 5 * f), Transparency = 1 })
		else
			gust.Size = Vector3.new(0.1, 5 * f, 5 * f)
			tween(gust, seconds * 0.7, { Size = Vector3.new(0.1, 2 * f, 2 * f), Transparency = 0.8 })
		end
		emitter(gust, {
			from = "ZephyrGlow",
			to = "Zephyr",
			rate = 0,
			life = NumberRange.new(0.4, 0.8),
			speed = NumberRange.new(3, 5),
			size = 0.25,
			spread = 180,
		}):Emit(if pulse then 16 else 8)
		local l = light(holder, "Zephyr", 2, 9 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Interrupt" then
		-- G43 Thunderclap. Placed: violet sparks circle the enemy's head (grey and brief when it shrugs the stun off).
		-- Its spell fizzling (pulse): a puff of violet smoke and a few dying sparks.
		local head = ground + Vector3.new(0, height * 1.9, 0)
		if pulse then
			local smoke = emitter(holder, {
				from = "Tempest",
				to = "Mist",
				rate = 0,
				life = NumberRange.new(0.6, 1.1),
				speed = NumberRange.new(1, 2.5),
				size = 1.1 * f,
				spread = 50,
			})
			smoke.LightEmission = 0.3
			smoke.Parent = newPart(model, "Puff", "Tempest")
			local puff = smoke.Parent :: Part
			puff.Transparency = 1
			puff.Size = Vector3.new(0.2, 0.2, 0.2)
			puff.CFrame = CFrame.new(head)
			smoke:Emit(10)
			emitter(puff, {
				from = "TempestGlow",
				to = "Mist",
				rate = 0,
				life = NumberRange.new(0.3, 0.6),
				speed = NumberRange.new(2, 4),
				size = 0.2,
				accel = Vector3.new(0, -10, 0),
				spread = 180,
			}):Emit(8)
		else
			local color = if resisted then "Mist" else "TempestGlow"
			local count = if resisted then 3 else 5
			local sparks = {}
			for i = 1, count do
				local spark = newPart(model, `Spark{i}`, color)
				spark.Shape = Enum.PartType.Ball
				spark.Size = Vector3.new(0.3, 0.3, 0.3) * f
				table.insert(sparks, { part = spark, angle = (i / count) * math.pi * 2 })
			end
			local spin = Instance.new("NumberValue")
			spin.Parent = holder
			local function place()
				for _, s in sparks do
					local a = s.angle + spin.Value
					s.part.Position = head
						+ Vector3.new(math.cos(a) * 1.1 * f, math.sin(a * 2) * 0.15, math.sin(a) * 1.1 * f)
				end
			end
			place()
			spin.Changed:Connect(place)
			tween(spin, seconds, { Value = math.pi * (if resisted then 1 else 3) }, Enum.EasingStyle.Linear)
			for _, s in sparks do
				task.delay(seconds * 0.7, function()
					if s.part.Parent then
						tween(s.part, seconds * 0.3, { Transparency = 1 })
					end
				end)
			end
		end
		local l = light(holder, "Tempest", if resisted then 1 else 2.5, 10 * f)
		tween(l, seconds, { Brightness = 0 })
	elseif kind == "Revive" then
		-- G44 Phoenix Rite: a ring of fire on the dais, then a pillar of flame rises through the ally and burns out in a
		-- shower of embers.
		local fireRing = newPart(model, "FireRing", "Ember")
		fireRing.Shape = Enum.PartType.Cylinder
		fireRing.Transparency = 0.3
		fireRing.Size = Vector3.new(0.12, 1 * f, 1 * f)
		fireRing.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
		tween(fireRing, seconds * 0.25, { Size = Vector3.new(0.12, 4.4 * f, 4.4 * f) })
		local pillar = newPart(model, "Pillar", "EmberGlow")
		pillar.Shape = Enum.PartType.Cylinder
		pillar.Transparency = 0.35
		pillar.Size = Vector3.new(0.1, 2.4 * f, 2.4 * f)
		pillar.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
		task.delay(seconds * 0.2, function()
			if pillar.Parent then
				local h = height * 3.2
				tween(pillar, seconds * 0.35, {
					Size = Vector3.new(h, 2.4 * f, 2.4 * f),
					CFrame = CFrame.new(ground + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				})
			end
		end)
		task.delay(seconds * 0.6, function()
			if pillar.Parent then
				tween(pillar, seconds * 0.4, { Transparency = 1, Size = pillar.Size * Vector3.new(1, 0.4, 0.4) })
				tween(fireRing, seconds * 0.4, { Transparency = 1 })
				emitter(holder, {
					from = "EmberGlow",
					to = "Burn",
					rate = 0,
					life = NumberRange.new(0.7, 1.2),
					speed = NumberRange.new(5, 9),
					size = 0.4,
					accel = Vector3.new(0, -8, 0),
					spread = 70,
				}):Emit(30)
			end
		end)
		local l = light(holder, "Ember", 0, 16 * f)
		tween(l, seconds * 0.5, { Brightness = 5 })
		task.delay(seconds * 0.5, function()
			tween(l, seconds * 0.5, { Brightness = 0 })
		end)
	elseif kind == "Heal" then
		-- A soft column of green light and warm motes rising through it.
		local column = newPart(model, "Column", "Health")
		column.Shape = Enum.PartType.Cylinder
		column.Transparency = 0.6
		column.Size = Vector3.new(height * 2.2, 0.6 * f, 0.6 * f)
		column.CFrame = CFrame.new(ground + Vector3.new(0, height * 1.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
		tween(column, seconds * 0.25, { Size = Vector3.new(height * 2.2, 3 * f, 3 * f) })
		task.delay(seconds * 0.35, function()
			if column.Parent then
				tween(column, seconds * 0.65, { Transparency = 1 })
			end
		end)
		for i = 1, StatusVisuals.HealMotes do
			local angle = math.random() * math.pi * 2
			local r = (0.4 + math.random() * 1.1) * f
			local mote = newPart(model, `Mote{i}`, if i % 3 == 0 then "EmberGlow" else "Health")
			mote.Shape = Enum.PartType.Ball
			mote.Size = Vector3.new(0.3, 0.3, 0.3)
			local start = ground + Vector3.new(math.cos(angle) * r, 0.2, math.sin(angle) * r)
			mote.Position = start
			mote.Transparency = 1
			task.delay((i / StatusVisuals.HealMotes) * seconds * 0.4, function()
				if mote.Parent then
					mote.Transparency = 0
					tween(mote, seconds * 0.6, {
						Position = start + Vector3.new(0, height * (1.6 + math.random() * 0.6), 0),
						Transparency = 1,
					}, Enum.EasingStyle.Sine)
				end
			end)
		end
		local l = light(holder, "Health", 3, 12 * f)
		tween(l, seconds, { Brightness = 0 })
	else
		model:Destroy()
		return nil
	end
	return model
end

return StatusVisuals
