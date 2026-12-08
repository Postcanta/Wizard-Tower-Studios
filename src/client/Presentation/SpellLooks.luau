--!strict
-- Signature spell looks (A: VFX overhaul). Owner: A.
-- A look gives a spell its school's identity at each beat EffectPlan times: Rune (the casting flourish while the rune
-- is drawn), Projectile (the flight), Strike (the charge before a strike lands), Impact (the hit) and Heal (the
-- manifestation). Beats start when EffectPlan says and hits land on the Impact beat, so health and the log change at
-- the moment of impact (U23); a look only decorates what the server decided. `power` (the spell's energy cost)
-- scales the spectacle. Reduce motion keeps every beat readable but drops shakes, flicker, orbits and most particles.
-- Sizes below are authored at arm's length; STAGE grows every size, reach and particle for the battle camera, which
-- sits about 50 studs from the enemy row (seen in Studio: at 1x an impact was a dot).

local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local VfxKit = require("./VfxKit")

type Cue = EffectPlan.Cue

export type Context = {
	view: ArenaView.ArenaView,
	root: Model,
	cue: Cue,
	from: Vector3, -- the caster's aim point (the target's when there is no caster)
	to: Vector3, -- the target's aim point
	ground: Vector3, -- the top of the target's dais (the caster's for Rune beats)
	color: Color3, -- the school's color
	glow: Color3, -- the school's glow
	power: number, -- spectacle: 1 for a 1-energy spell, +0.2 per extra energy; sets counts and shake
	scale: number, -- power * STAGE: multiplies every size and reach
	stage: number, -- STAGE alone, for reaches that should not grow with power
	reduce: boolean,
	count: (n: number) -> number, -- a particle count trimmed for reduce motion and small screens
}

type Beat = (Context) -> ()
type Look = { school: string, life: number, beats: { [string]: Beat } }

local SpellLooks = {}

local WHITE = Color3.new(1, 1, 1)
local UP = Vector3.yAxis
local T = VfxKit.Textures
local STAGE = 1.8

-- Particles grow with the look: size, speed and pull are authored like every other size, at scale 1.
local function staged(ctx: Context, o: VfxKit.BurstOptions): VfxKit.BurstOptions
	local k = ctx.scale
	o.size *= k
	o.speed = NumberRange.new(o.speed.Min * k, o.speed.Max * k)
	if o.accel then
		o.accel *= k
	end
	return o
end

local function burst(ctx: Context, at: CFrame, color: Color3, o: VfxKit.BurstOptions): ParticleEmitter
	return VfxKit.burst(ctx.root, at, color, staged(ctx, o))
end

local function particles(ctx: Context, holder: BasePart, color: Color3, o: VfxKit.BurstOptions): ParticleEmitter
	return VfxKit.particles(holder, color, staged(ctx, o))
end

local function hand(ctx: Context): (Vector3, CFrame)
	local frame = ctx.cue.fromId and ArenaView.castFrame(ctx.view, ctx.cue.fromId)
	if frame then
		return frame.Position + frame.LookVector * 1.4, frame
	end
	return ctx.from, CFrame.lookAt(ctx.from, ctx.to)
end

-- The flight from caster to target over the beat, along a shallow arc; `place(cframe, alpha)` moves the pieces.
local function fly(ctx: Context, arc: number, place: (CFrame, number) -> (), style: string?)
	local from, to = ctx.from, ctx.to
	VfxKit.animate(ctx.root, ctx.cue.duration, function(alpha)
		local a = if style == "accelerate" then alpha * alpha else alpha
		local at = from:Lerp(to, a) + UP * math.sin(math.pi * a) * arc
		local ahead = from:Lerp(to, math.min(a + 0.05, 1)) + UP * math.sin(math.pi * math.min(a + 0.05, 1)) * arc
		local look = if (ahead - at).Magnitude > 1e-3 then ahead else at + (to - from).Unit
		place(CFrame.lookAt(at, look), alpha)
	end)
end

-- Pieces that fly outward from `at`, tumbling, and fade: debris for shatters and bursts.
local function scatter(at: Vector3, pieces: { BasePart }, reach: number, seconds: number)
	local rng = Random.new()
	for _, piece in pieces do
		local direction = rng:NextUnitVector()
		direction = Vector3.new(direction.X, math.abs(direction.Y) * 0.8 + 0.2, direction.Z).Unit
		local goal = CFrame.lookAt(at + direction * reach * rng:NextNumber(0.6, 1), at + direction * reach * 2)
			* CFrame.Angles(rng:NextNumber(-3, 3), rng:NextNumber(-3, 3), 0)
		VfxKit.tween(piece, seconds, { CFrame = goal, Transparency = 1 }, Enum.EasingStyle.Quart)
	end
end

local looks: { [string]: Look } = {}

-- Ember: Cinder Bolt. A comet of flame that bursts into a crown of fire.
looks.CinderBolt = {
	school = "Ember",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = ctx.cue.drawSeconds or 0
			local flames: { BasePart } = {}
			for i = 1, 3 do
				local flame = VfxKit.mesh(ctx.root, "Flame", 0.45 * ctx.scale, ctx.glow, CFrame.new(at))
				flame.Transparency = 0.15
				flames[i] = flame
			end
			VfxKit.animate(ctx.root, math.max(draw, 0.2), function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 7
				for i, flame in flames do
					local angle = spin + i * math.pi * 2 / 3
					local radius = 1.3 * ctx.scale * (1 - alpha * 0.7)
					local offset =
						Vector3.new(math.cos(angle) * radius, (alpha * 0.8 - 0.4) * ctx.scale, math.sin(angle) * radius)
					flame.CFrame = CFrame.new(at + offset) * CFrame.Angles(0, -angle, 0)
				end
			end)
			task.delay(draw, function()
				for _, flame in flames do
					VfxKit.tween(flame, 0.15, { Transparency = 1, Size = flame.Size * 0.3 })
				end
				VfxKit.flash(ctx.root, at, ctx.glow, 1.4 * ctx.scale, 0.3, ctx.reduce)
			end)
			burst(ctx, CFrame.new(at), ctx.color, {
				count = ctx.count(14),
				speed = NumberRange.new(1, 3),
				size = 0.35,
				life = 0.9,
				texture = T.Fire,
				accel = UP * 4,
				fade = ctx.glow,
			})
		end,
		Projectile = function(ctx)
			local size = ctx.scale
			local core = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(WHITE, 0.5),
				Vector3.one * 0.9 * size,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			local shell =
				VfxKit.part(ctx.root, ctx.color, Vector3.one * 1.7 * size, CFrame.new(ctx.from), Enum.PartType.Ball)
			shell.Transparency = 0.45
			local tail = VfxKit.mesh(ctx.root, "Flame", 0.9 * size, ctx.color, CFrame.new(ctx.from))
			tail.Transparency = 0.2
			VfxKit.trail(core, ctx.glow, 1.2 * size, 0.22, ctx.color)
			local stream = particles(ctx, core, ctx.color, {
				count = 0,
				speed = NumberRange.new(0.5, 1.5),
				size = 0.8,
				life = 0.35,
				texture = T.Fire,
				fade = Color3.fromRGB(120, 30, 10),
			})
			stream.Rate = ctx.count(70)
			stream.Enabled = true
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = ctx.glow, 10 * size, 2
			light.Parent = core
			fly(ctx, 1.2, function(frame, alpha)
				core.CFrame = frame
				shell.CFrame = frame * CFrame.Angles(0, 0, alpha * 12)
				tail.CFrame = frame * CFrame.new(0, 0, 1.1 * size) * CFrame.Angles(math.rad(90), 0, 0)
			end)
			task.delay(ctx.cue.duration, function()
				stream.Enabled = false
				for _, piece in { core, shell, tail } do
					piece.Transparency = 1
				end
			end)
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.3)
			VfxKit.flash(ctx.root, ctx.to, ctx.glow, 2.6 * s, 0.35, ctx.reduce)
			local tongues = 5 + math.floor(2 * ctx.power)
			for i = 1, tongues do
				local angle = i * math.pi * 2 / tongues
				local tilt = CFrame.Angles(0, angle, 0) * CFrame.Angles(0, 0, math.rad(35))
				local flame = VfxKit.mesh(
					ctx.root,
					"Flame",
					0.6 * s,
					if i % 2 == 0 then ctx.glow else ctx.color,
					CFrame.new(ctx.to) * tilt
				)
				VfxKit.tween(flame, 0.45, {
					Size = VfxKit.MeshSizes.Flame * 1.5 * s,
					CFrame = CFrame.new(ctx.to + Vector3.new(math.cos(angle), 0.8, math.sin(angle)) * 2.2 * s) * tilt,
					Transparency = 1,
				})
			end
			burst(ctx, CFrame.new(ctx.to), ctx.glow, {
				count = ctx.count(math.floor(26 * ctx.power)),
				speed = NumberRange.new(8, 16),
				size = 0.9,
				life = 0.5,
				texture = T.Fire,
				drag = 5,
				fade = ctx.color,
			})
			burst(ctx, CFrame.new(ctx.to), ctx.glow:Lerp(WHITE, 0.4), {
				count = ctx.count(20),
				speed = NumberRange.new(14, 24),
				size = 0.25,
				life = 0.7,
				accel = -UP * 25,
				fade = ctx.color,
			})
			burst(ctx, CFrame.new(ctx.to), Color3.fromRGB(60, 40, 35), {
				count = ctx.count(6),
				speed = NumberRange.new(2, 4),
				size = 2.2,
				life = 1.3,
				texture = T.Smoke,
				glow = 0,
				accel = UP * 2,
			})
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6 * s, 0.45)
			VfxKit.shake(0.18 * ctx.power, 0.3, ctx.reduce)
		end,
	},
}

-- Glacier: Frost Lance. A crystal spear that impales, then shatters into a crown of ice.
looks.FrostLance = {
	school = "Glacier",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, frame = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			for i = 1, 5 do
				local angle = i * math.pi * 2 / 5
				local offset = (frame.RightVector * math.cos(angle) + frame.UpVector * math.sin(angle))
					* 2.4
					* ctx.scale
				local shard = VfxKit.mesh(ctx.root, "Shard", 0.8 * ctx.scale, ctx.glow, CFrame.lookAt(at + offset, at))
				shard.Transparency = 0.6
				VfxKit.tween(shard, draw, {
					CFrame = CFrame.lookAt(at + offset * 0.25, at),
					Transparency = 0.05,
				}, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
				task.delay(draw, function()
					VfxKit.tween(shard, 0.15, { Transparency = 1 })
				end)
			end
			task.delay(draw, function()
				VfxKit.flash(ctx.root, at, ctx.glow, 1.3 * ctx.scale, 0.3, ctx.reduce)
			end)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, ctx.scale, 3.5 * ctx.scale, draw + 0.3)
			burst(ctx, CFrame.new(at), ctx.glow:Lerp(WHITE, 0.5), {
				count = ctx.count(10),
				speed = NumberRange.new(0.5, 1.5),
				size = 1.2,
				life = 1,
				texture = T.Smoke,
				glow = 0.4,
			})
		end,
		Projectile = function(ctx)
			local lance =
				VfxKit.mesh(ctx.root, "Lance", 0.95 * ctx.scale, ctx.glow:Lerp(WHITE, 0.35), CFrame.new(ctx.from))
			VfxKit.trail(lance, ctx.glow, 0.9 * ctx.scale, 0.25, ctx.color)
			local frost = particles(ctx, lance, ctx.glow:Lerp(WHITE, 0.6), {
				count = 0,
				speed = NumberRange.new(0.2, 1),
				size = 0.3,
				life = 0.5,
			})
			frost.Rate = ctx.count(60)
			frost.Enabled = true
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = ctx.glow, 9 * ctx.scale, 2
			light.Parent = lance
			fly(ctx, 0.3, function(frame, alpha)
				lance.CFrame = frame * CFrame.Angles(0, 0, if ctx.reduce then 0 else alpha * 9)
			end, "accelerate")
			task.delay(ctx.cue.duration, function()
				frost.Enabled = false
				VfxKit.tween(lance, 0.1, { Transparency = 1 })
			end)
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.to, 1.1)
			VfxKit.flash(ctx.root, ctx.to, ctx.glow:Lerp(WHITE, 0.4), 2.4 * s, 0.3, ctx.reduce)
			local shards: { BasePart } = {}
			for i = 1, 8 + math.floor(3 * ctx.power) do
				local shard = VfxKit.mesh(
					ctx.root,
					"Shard",
					(0.7 + (i % 3) * 0.3) * s,
					ctx.glow:Lerp(WHITE, (i % 2) * 0.4),
					CFrame.new(ctx.to)
				)
				table.insert(shards, shard)
			end
			scatter(ctx.to, shards, 5 * s, 0.7)
			for i = 1, 5 do
				local angle = i * math.pi * 2 / 5 + 0.3
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local base = ctx.ground + out * 1.8 * s
				local tip = base + (UP * 3 + out * 1.2) * s
				local spike = VfxKit.mesh(ctx.root, "Shard", 1.8 * s, ctx.glow, CFrame.lookAt(base - UP * 1.5 * s, tip))
				VfxKit.tween(spike, 0.12, { CFrame = CFrame.lookAt(base + UP * 0.6 * s, tip) }, Enum.EasingStyle.Back)
				task.delay(0.55, function()
					VfxKit.tween(spike, 0.4, { Transparency = 1, CFrame = CFrame.lookAt(base - UP * s, tip) })
				end)
			end
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.glow, 1, 6.5 * s, 0.5)
			burst(ctx, CFrame.new(ctx.to), ctx.glow:Lerp(WHITE, 0.7), {
				count = ctx.count(math.floor(24 * ctx.power)),
				speed = NumberRange.new(10, 18),
				size = 0.3,
				life = 0.6,
				drag = 3,
				accel = -UP * 10,
			})
			burst(ctx, CFrame.new(ctx.ground), ctx.glow:Lerp(WHITE, 0.6), {
				count = ctx.count(8),
				speed = NumberRange.new(2, 5),
				size = 2.5,
				life = 1.1,
				texture = T.Smoke,
				glow = 0.3,
				spread = 70,
			})
			VfxKit.shake(0.22 * ctx.power, 0.3, ctx.reduce)
		end,
	},
}

-- Tempest: Static Strike. A storm sigil gathers over the target, then branching lightning and a shockwave.
local SIGIL_HEIGHT = 15

looks.StaticStrike = {
	school = "Tempest",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local rng = Random.new()
			local sparks = if ctx.reduce then 1 else 4
			for i = 0, sparks - 1 do
				task.delay(draw * i / sparks, function()
					local a = at + rng:NextUnitVector() * 1.6 * ctx.scale
					VfxKit.bolt(ctx.root, a, at + rng:NextUnitVector() * 0.3 * ctx.scale, ctx.glow, {
						width = 0.08 * ctx.scale,
						jag = 0.4 * ctx.scale,
						forks = 0,
						seconds = 0.2,
						reduce = ctx.reduce,
						rng = rng,
					})
				end)
			end
			task.delay(draw, function()
				VfxKit.flash(ctx.root, at, ctx.glow, 1.3 * ctx.scale, 0.25, ctx.reduce)
			end)
			burst(ctx, CFrame.new(at), ctx.glow:Lerp(WHITE, 0.4), {
				count = ctx.count(12),
				speed = NumberRange.new(4, 9),
				size = 0.2,
				life = 0.4,
				drag = 6,
			})
		end,
		Strike = function(ctx)
			local sky = ctx.to + UP * SIGIL_HEIGHT
			local outer = VfxKit.ring(
				ctx.root,
				CFrame.new(sky),
				ctx.color,
				5.5 * ctx.scale,
				3.5 * ctx.scale,
				ctx.cue.duration + 0.4
			)
			local inner = VfxKit.ring(ctx.root, CFrame.new(sky), ctx.glow, 1, 2.2 * ctx.scale, ctx.cue.duration + 0.4)
			VfxKit.animate(ctx.root, ctx.cue.duration + 0.3, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 6
				outer.CFrame = CFrame.new(sky) * CFrame.Angles(0, spin, 0)
				inner.CFrame = CFrame.new(sky) * CFrame.Angles(0, -spin * 1.5, 0)
			end)
			local cloud = burst(ctx, CFrame.new(sky), ctx.color:Lerp(Color3.new(), 0.4), {
				count = ctx.count(10),
				speed = NumberRange.new(1, 3),
				size = 4,
				life = 1,
				texture = T.Smoke,
				glow = 0.2,
				spread = 180,
			})
			cloud.Transparency = NumberSequence.new(0.3, 1)
			VfxKit.flash(ctx.root, sky, ctx.glow, 1.6 * ctx.scale, ctx.cue.duration + 0.2, ctx.reduce)
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			local sky = ctx.to + UP * SIGIL_HEIGHT
			local rng = Random.new()
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to)
			VfxKit.bolt(ctx.root, sky, ctx.ground + UP * 0.3, ctx.glow, {
				width = 0.28 * s,
				jag = 1.6 * ctx.stage,
				forks = 2 + math.floor(ctx.power),
				seconds = 0.45,
				reduce = ctx.reduce,
				rng = rng,
			})
			if not ctx.reduce then
				task.delay(0.06, function()
					VfxKit.bolt(ctx.root, sky + rng:NextUnitVector() * 1.5 * s, ctx.to, ctx.color:Lerp(WHITE, 0.3), {
						width = 0.14 * s,
						jag = 1.2 * ctx.stage,
						forks = 1,
						seconds = 0.3,
						reduce = false,
						rng = rng,
					})
				end)
			end
			VfxKit.flash(ctx.root, ctx.to, ctx.glow:Lerp(WHITE, 0.5), 2.8 * s, 0.3, ctx.reduce)
			local floor = CFrame.new(ctx.ground + UP * 0.25)
			VfxKit.ring(ctx.root, floor, ctx.glow, 1, 8 * s, 0.3)
			task.delay(0.08, function()
				VfxKit.ring(ctx.root, floor, ctx.color, 0.8, 5.5 * s, 0.35)
			end)
			for i = 1, if ctx.reduce then 2 else 4 do
				local angle = i * math.pi / 2 + rng:NextNumber(-0.4, 0.4)
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				VfxKit.bolt(ctx.root, ctx.ground + UP * 0.3, ctx.ground + out * 5 * s + UP * 0.2, ctx.glow, {
					width = 0.1 * s,
					jag = 0.6 * s,
					forks = 0,
					seconds = 0.3,
					reduce = ctx.reduce,
					rng = rng,
				})
			end
			burst(ctx, CFrame.new(ctx.to), ctx.glow:Lerp(WHITE, 0.5), {
				count = ctx.count(math.floor(28 * ctx.power)),
				speed = NumberRange.new(12, 22),
				size = 0.25,
				life = 0.35,
				drag = 4,
			})
			VfxKit.shake(0.3 * ctx.power, 0.35, ctx.reduce)
		end,
	},
}

-- Verdant: Bloom. A glowing bud drifts to the ally and opens into a great flower that rains light upward.
local function petals(
	ctx: Context,
	center: CFrame,
	count: number,
	scale: number,
	color: Color3,
	offset: number
): { BasePart }
	local list = {}
	for i = 1, count do
		local hinge = center * CFrame.Angles(0, i * math.pi * 2 / count + offset, 0)
		local petal = VfxKit.mesh(ctx.root, "Petal", scale, color, hinge)
		petal:SetAttribute("Yaw", i * math.pi * 2 / count + offset)
		table.insert(list, petal)
	end
	return list
end

local function hingePetals(list: { BasePart }, center: CFrame, scale: number, pitch: number)
	local half = VfxKit.MeshSizes.Petal.Z * scale / 2
	for _, petal in list do
		local yaw = petal:GetAttribute("Yaw") :: number
		petal.CFrame = center * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, -half)
	end
end

looks.Bloom = {
	school = "Verdant",
	life = 3,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local leaves = petals(ctx, CFrame.new(ctx.ground), 3, 0.55 * ctx.scale, ctx.color, 0)
			VfxKit.animate(ctx.root, draw + 0.2, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 8
				for i, leaf in leaves do
					local angle = spin + i * math.pi * 2 / 3
					local height = (0.5 + alpha * 3.5) * ctx.scale
					local reach = 1.6 * ctx.scale
					local position = ctx.ground + Vector3.new(math.cos(angle) * reach, height, math.sin(angle) * reach)
					leaf.CFrame =
						CFrame.lookAt(position, position + Vector3.new(-math.sin(angle), 0.4, math.cos(angle)))
					leaf.Transparency = alpha ^ 3
				end
			end)
			task.delay(draw, function()
				VfxKit.flash(ctx.root, at, ctx.glow, 1.2 * ctx.scale, 0.3, ctx.reduce)
			end)
			burst(ctx, CFrame.new(ctx.ground), ctx.glow, {
				count = ctx.count(12),
				speed = NumberRange.new(1, 3),
				size = 0.3,
				life = 1.2,
				accel = UP * 3,
				spread = 40,
			})
		end,
		Projectile = function(ctx)
			local seed = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(WHITE, 0.4),
				Vector3.one * 0.7 * ctx.scale,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			VfxKit.trail(seed, ctx.glow, 0.7 * ctx.scale, 0.4, ctx.color)
			local bud = petals(ctx, CFrame.new(ctx.from), 4, 0.6 * ctx.scale, ctx.color, 0)
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = ctx.glow, 8 * ctx.scale, 1.5
			light.Parent = seed
			fly(ctx, 2.2, function(frame, alpha)
				seed.CFrame = frame
				hingePetals(
					bud,
					CFrame.new(frame.Position - UP * 0.3 * ctx.scale) * CFrame.Angles(0, alpha * 10, 0),
					0.6 * ctx.scale,
					math.rad(70)
				)
			end)
			task.delay(ctx.cue.duration, function()
				seed.Transparency = 1
				for _, petal in bud do
					petal.Transparency = 1
				end
			end)
		end,
		Heal = function(ctx)
			local s = ctx.scale
			local center = CFrame.new(ctx.ground + UP * 0.2)
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to)
			local outer = petals(ctx, center, 8, 1.7 * s, ctx.color, 0)
			local inner = petals(ctx, center, 6, 1.15 * s, ctx.glow, math.pi / 6)
			local pistil =
				VfxKit.part(ctx.root, Color3.fromRGB(255, 226, 120), Vector3.one * 0.4, center, Enum.PartType.Ball)
			VfxKit.tween(pistil, 0.5, { Size = Vector3.one * 1.3 * s }, Enum.EasingStyle.Back)
			local opening = if ctx.reduce then 0.2 else 0.55
			VfxKit.animate(ctx.root, opening, function(alpha)
				local ease = 1 - (1 - alpha) ^ 3
				hingePetals(outer, center, 1.7 * s, math.rad(80 - 62 * ease))
				hingePetals(inner, center, 1.15 * s, math.rad(85 - 45 * ease))
			end)
			VfxKit.ring(ctx.root, center, ctx.glow, 1, 5.5 * s, 0.8)
			task.delay(opening, function()
				burst(ctx, center, ctx.glow:Lerp(Color3.fromRGB(255, 230, 140), 0.4), {
					count = ctx.count(math.floor(30 * ctx.power)),
					speed = NumberRange.new(3, 7),
					size = 0.35,
					life = 1.3,
					accel = UP * 5,
					spread = 35,
					drag = 1,
				})
				local column = VfxKit.part(
					ctx.root,
					ctx.glow,
					Vector3.new(0.5, 1.4 * s, 1.4 * s),
					center * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
					Enum.PartType.Cylinder
				)
				column.Transparency = 0.65
				VfxKit.tween(column, 0.9, {
					Size = Vector3.new(9 * s, 1.2 * s, 1.2 * s),
					CFrame = center * CFrame.new(0, 4.5 * s, 0) * CFrame.Angles(0, 0, math.rad(90)),
					Transparency = 1,
				})
				for _, petal in outer do
					VfxKit.tween(petal, 0.8, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
				for _, petal in inner do
					VfxKit.tween(petal, 0.7, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
				VfxKit.tween(pistil, 0.7, { Transparency = 1 })
			end)
		end,
	},
}

-- Zephyr: Wind Blade. Three layered crescents of wind, then a compressed-air blast and an X-cut.
looks.WindBlade = {
	school = "Zephyr",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local rings = {}
			for i = 1, 2 do
				rings[i] = VfxKit.ring(
					ctx.root,
					CFrame.new(ctx.ground),
					ctx.glow,
					(1.4 + i * 0.4) * ctx.scale,
					(1.8 + i * 0.5) * ctx.scale,
					draw + 0.25
				)
			end
			VfxKit.animate(ctx.root, draw + 0.2, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 9
				for i, ring in rings do
					ring.CFrame = CFrame.new(ctx.ground + UP * (0.8 + i * 1.3 + alpha) * ctx.scale)
						* CFrame.Angles(0, spin * (if i == 1 then 1 else -1), 0)
						* CFrame.Angles(math.rad(14) * (if i == 1 then 1 else -1), 0, 0)
				end
			end)
			burst(ctx, CFrame.new(ctx.ground), ctx.glow:Lerp(WHITE, 0.5), {
				count = ctx.count(14),
				speed = NumberRange.new(4, 8),
				size = 0.2,
				life = 0.6,
				spread = 80,
				drag = 2,
			})
		end,
		Projectile = function(ctx)
			local layers = { { 1, 0.15, 0, 0 }, { 0.8, 0.35, math.rad(-16), 0.05 }, { 0.65, 0.5, math.rad(16), 0.1 } }
			for _, layer in layers do
				local scale, fade, roll, lag = layer[1] * ctx.scale, layer[2], layer[3], layer[4]
				local blade = VfxKit.mesh(ctx.root, "Slash", scale, ctx.glow:Lerp(WHITE, 0.3), CFrame.new(ctx.from))
				blade.Transparency = 1
				VfxKit.trail(blade, ctx.glow, 0.5 * scale, 0.15)
				task.delay(lag, function()
					blade.Transparency = fade
					fly(ctx, 0.4, function(frame, alpha)
						blade.CFrame = frame * CFrame.Angles(0, 0, roll)
						if alpha >= 1 then
							VfxKit.tween(blade, 0.12, { Transparency = 1 })
						end
					end)
				end)
			end
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			local facing = CFrame.lookAt(ctx.to, ctx.from)
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 1.2)
			local air = VfxKit.part(ctx.root, ctx.glow, Vector3.one * 1.5 * s, CFrame.new(ctx.to), Enum.PartType.Ball)
			air.Material = Enum.Material.ForceField
			VfxKit.tween(air, 0.4, { Size = Vector3.one * 8 * s, Transparency = 1 })
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.glow, 1, 7 * s, 0.4)
			VfxKit.ring(ctx.root, facing * CFrame.Angles(math.rad(90), 0, 0), WHITE, 0.8, 5 * s, 0.3)
			-- The X-cut faces the camera so it reads from any seat.
			local camera = workspace.CurrentCamera
			local eye = if camera then camera.CFrame.Position else ctx.from
			local toward = CFrame.lookAt(ctx.to, eye) * CFrame.Angles(math.rad(-90), 0, 0)
			for _, roll in { math.rad(45), math.rad(-45) } do
				local cut = VfxKit.mesh(ctx.root, "Slash", 0.9 * s, WHITE, toward * CFrame.Angles(0, roll, 0))
				VfxKit.tween(cut, 0.28, { Size = VfxKit.MeshSizes.Slash * 1.4 * s, Transparency = 1 })
			end
			local lines: { BasePart } = {}
			for i = 1, if ctx.reduce then 4 else 9 do
				local line = VfxKit.part(
					ctx.root,
					ctx.glow:Lerp(WHITE, 0.5),
					Vector3.new(0.08, 0.08, 2.4) * s,
					CFrame.new(ctx.to)
				)
				line.Transparency = 0.2
				table.insert(lines, line)
				local angle = i * math.pi * 2 / 9
				line.CFrame =
					CFrame.lookAt(ctx.to, ctx.to + Vector3.new(math.cos(angle), math.sin(i) * 0.4, math.sin(angle)))
			end
			for _, line in lines do
				VfxKit.tween(line, 0.3, { CFrame = line.CFrame * CFrame.new(0, 0, -5 * s), Transparency = 1 })
			end
			burst(ctx, CFrame.new(ctx.ground), ctx.glow:Lerp(WHITE, 0.7), {
				count = ctx.count(10),
				speed = NumberRange.new(6, 12),
				size = 1.6,
				life = 0.6,
				texture = T.Smoke,
				glow = 0.3,
				spread = 85,
				drag = 4,
			})
			VfxKit.shake(0.2 * ctx.power, 0.25, ctx.reduce)
		end,
	},
}

SpellLooks.Looks = looks

-- Plays a cue's signature beat. Returns the beat's holder and how long it lives, or nil when the look has no beat
-- for this cue (the plain effect plays instead).
function SpellLooks.play(view: ArenaView.ArenaView, folder: Instance, cue: Cue, reduce: boolean): (Model?, number)
	local look = cue.look and looks[cue.look]
	local beat = look and look.beats[cue.effect]
	local to = ArenaView.aimPoint(view, cue.toId)
	if not (look and beat and to) then
		return nil, 0
	end
	local from = if cue.fromId then ArenaView.aimPoint(view, cue.fromId) else nil
	local groundId = if cue.effect == "Rune" and cue.fromId then cue.fromId else cue.toId
	local ground = ArenaView.groundPoint(view, groundId)
	local small = VfxKit.small()
	local power = 0.8 + 0.2 * (cue.power or 1)
	local root = Instance.new("Model")
	root.Name = `{cue.look}{cue.effect}`
	root.Parent = folder
	local context: Context = {
		view = view,
		root = root,
		cue = cue,
		from = from or to,
		to = to,
		ground = ground or (to - UP * 3),
		color = Palette.color(look.school),
		glow = Palette.color(look.school .. "Glow"),
		power = power,
		scale = power * STAGE,
		stage = STAGE,
		reduce = reduce,
		count = function(n: number): number
			return math.max(1, math.floor(n * (if reduce then 0.4 else 1) * (if small then 0.6 else 1)))
		end,
	}
	local ok, problem = pcall(beat, context)
	if not ok then
		warn(`SpellLooks {root.Name}: {problem}`)
	end
	return root, look.life
end

return SpellLooks
