--!strict
-- Ember's signature looks (A: VFX overhaul; batch 1). Owner: A.
-- Ember is fire that spreads and lingers: flames that coil, dive and crown on impact, smoke and falling embers. Its
-- support spells burn a hearth's warm gold. A status that lands after a beat (a burn, a boost, a mark, regrowth, the
-- rebirth pillar, a cleanse) keeps its own look (StatusVisuals) and plays right after these beats.

local ArenaView = require("./ArenaView")
local LookKit = require("./LookKit")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local VfxKit = require("./VfxKit")

type Context = LookKit.Context
type Look = LookKit.Look

local WHITE, UP = LookKit.WHITE, LookKit.UP
local T = VfxKit.Textures
local burst, stream, hand, fly = LookKit.burst, LookKit.stream, LookKit.hand, LookKit.fly
local GOLD = Palette.color("Gold")
local HEALTH = Palette.color("Health")
local CHAR = Color3.fromRGB(120, 30, 10) -- a flame's dark end
local SMOKE = Color3.fromRGB(60, 40, 35)
local ROLL_OUT = math.rad(35)

local looks: { [string]: Look } = {}

-- A crown of flame tongues leaning out from `at`, flaring outward to `reach` and growing `grow` times as they fade;
-- they alternate the school's glow and color unless `colors` says otherwise.
local function crown(
	ctx: Context,
	at: Vector3,
	count: number,
	size: number,
	reach: number,
	seconds: number,
	grow: number,
	colors: { Color3 }?
)
	local pair = colors or { ctx.glow, ctx.color }
	for i = 1, count do
		local angle = i * math.pi * 2 / count
		local tilt = CFrame.Angles(0, angle, 0) * CFrame.Angles(0, 0, ROLL_OUT)
		local flame = VfxKit.mesh(ctx.root, "Flame", size, pair[i % #pair + 1], CFrame.new(at) * tilt)
		VfxKit.tween(flame, seconds, {
			Size = VfxKit.MeshSizes.Flame * size * grow,
			CFrame = CFrame.new(at + Vector3.new(math.cos(angle), 0.8, math.sin(angle)) * reach) * tilt,
			Transparency = 1,
		})
	end
end

-- The hit everyone shares: a flash, fire flung out, sparks that fall, smoke that rises.
local function blaze(ctx: Context, at: Vector3, s: number, fire: number)
	VfxKit.flash(ctx.root, at, ctx.glow, 2.6 * s, 0.35, ctx.reduce)
	burst(ctx, CFrame.new(at), ctx.glow, {
		count = ctx.count(math.floor(fire * ctx.power)),
		speed = NumberRange.new(8, 16),
		size = 0.9,
		life = 0.5,
		texture = T.Fire,
		drag = 5,
		fade = ctx.color,
	})
	burst(ctx, CFrame.new(at), ctx.glow:Lerp(WHITE, 0.4), {
		count = ctx.count(16),
		speed = NumberRange.new(12, 22),
		size = 0.25,
		life = 0.7,
		accel = -UP * 25,
		fade = ctx.color,
	})
	burst(ctx, CFrame.new(at), SMOKE, {
		count = ctx.count(6),
		speed = NumberRange.new(2, 4),
		size = 2.2,
		life = 1.3,
		texture = T.Smoke,
		glow = 0,
		accel = UP * 2,
	})
end

-- A body of glowing beads, head first and biggest, for the serpent and the wyrm.
local function fireBody(ctx: Context, count: number, size: number, at: Vector3): { BasePart }
	local body = {}
	for i = 1, count do
		local k = 1 - (i - 1) / count * 0.7
		local color = if i == 1 then ctx.glow:Lerp(WHITE, 0.35) elseif i % 2 == 0 then ctx.color else ctx.glow
		local bead = VfxKit.part(ctx.root, color, Vector3.one * size * k, CFrame.new(at), Enum.PartType.Ball)
		bead.Transparency = if i == 1 then 0 else 0.1 + 0.45 * (i - 1) / count
		body[i] = bead
	end
	return body
end

-- Two flame horns for a head (placed by `slither`).
local function horns(ctx: Context, size: number, at: Vector3): { BasePart }
	return {
		VfxKit.mesh(ctx.root, "Flame", size, ctx.glow, CFrame.new(at)),
		VfxKit.mesh(ctx.root, "Flame", size, ctx.glow, CFrame.new(at)),
	}
end

-- Moves a body along `path` with its head at `t` and each bead `gap` behind the last; beads past the path's end are
-- gone (into the target or the ground). The horns sweep back from the head.
local function slither(
	body: { BasePart },
	crest: { BasePart },
	path: (number) -> Vector3,
	t: number,
	gap: number,
	size: number,
	fallback: Vector3
)
	for i, bead in body do
		local u = t - (i - 1) * gap
		bead.CFrame = CFrame.new(path(math.clamp(u, 0, 1)))
		if u > 1 then
			bead.Transparency = 1
		end
	end
	local head = LookKit.along(path, math.clamp(t, 0, 1), fallback)
	for k, horn in crest do
		local side = if k == 1 then -1 else 1
		horn.CFrame = head
			* CFrame.new(side * 0.3 * size, 0.3 * size, 0.15 * size)
			* CFrame.Angles(math.rad(70), 0, math.rad(side * 25))
		if t > 1 then
			horn.Transparency = 1
		end
	end
end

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
			local fire = stream(ctx, core, ctx.color, 70, {
				count = 0,
				speed = NumberRange.new(0.5, 1.5),
				size = 0.8,
				life = 0.35,
				texture = T.Fire,
				fade = CHAR,
			})
			LookKit.light(core, ctx.glow, 10 * size, 2)
			fly(ctx, 1.2, function(frame, alpha)
				core.CFrame = frame
				shell.CFrame = frame * CFrame.Angles(0, 0, alpha * 12)
				tail.CFrame = frame * CFrame.new(0, 0, 1.1 * size) * CFrame.Angles(math.rad(90), 0, 0)
			end)
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
				for _, piece in { core, shell, tail } do
					piece.Transparency = 1
				end
			end)
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.3)
			crown(ctx, ctx.to, 5 + math.floor(2 * ctx.power), 0.6 * s, 2.2 * s, 0.45, 2.5)
			blaze(ctx, ctx.to, s, 26)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6 * s, 0.45)
			VfxKit.shake(0.18 * ctx.power, 0.3, ctx.reduce)
		end,
	},
}

-- Ember: Flame Serpent. Flames spiral up the caster; a serpent of fire slithers across, bites, and coils round its
-- prey as the burn takes hold.
local function serpentPath(ctx: Context, sway: number, arc: number): (number) -> Vector3
	local from, to = ctx.from, ctx.to
	local side = (to - from):Cross(UP)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	return function(t: number): Vector3
		return from:Lerp(to, t) + side * math.sin(t * math.pi * 3) * sway + UP * math.sin(math.pi * t) * arc
	end
end

looks.FlameSerpent = {
	school = "Ember",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local flames: { BasePart } = {}
			for i = 1, 6 do
				local flame = VfxKit.mesh(
					ctx.root,
					"Flame",
					0.5 * ctx.scale,
					if i % 2 == 0 then ctx.glow else ctx.color,
					CFrame.new(ctx.ground)
				)
				flame.Transparency = 0.1
				flames[i] = flame
			end
			-- A helix of flame climbs from the dais and winds into the hand.
			VfxKit.animate(ctx.root, draw, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 9
				local center = ctx.ground:Lerp(at, alpha)
				for i, flame in flames do
					local angle = spin + i * math.pi / 3
					local radius = 1.6 * ctx.scale * (1 - alpha * 0.65)
					local height = ((i - 1) / 5 - 0.5) * 1.4 * ctx.scale * (1 - alpha)
					flame.CFrame = CFrame.new(
						center + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
					) * CFrame.Angles(0, -angle, 0)
				end
			end)
			task.delay(draw, function()
				for _, flame in flames do
					VfxKit.tween(flame, 0.15, { Transparency = 1, Size = flame.Size * 0.3 })
				end
				VfxKit.flash(ctx.root, at, ctx.glow, 1.6 * ctx.scale, 0.3, ctx.reduce)
			end)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, ctx.scale, 3.5 * ctx.scale, draw + 0.3)
			burst(ctx, CFrame.new(ctx.ground), ctx.color, {
				count = ctx.count(16),
				speed = NumberRange.new(1, 3),
				size = 0.4,
				life = 1,
				texture = T.Fire,
				accel = UP * 5,
				spread = 30,
				fade = ctx.glow,
			})
		end,
		Projectile = function(ctx)
			local size = ctx.scale
			local body = fireBody(ctx, 16, 0.8 * size, ctx.from)
			local crest = horns(ctx, 0.45 * size, ctx.from)
			VfxKit.trail(body[1], ctx.glow, 0.7 * size, 0.3, ctx.color)
			local fire = stream(ctx, body[1], ctx.color, 60, {
				count = 0,
				speed = NumberRange.new(0.5, 1.5),
				size = 0.6,
				life = 0.4,
				texture = T.Fire,
				fade = CHAR,
			})
			LookKit.light(body[1], ctx.glow, 10 * size, 2)
			local path = serpentPath(ctx, if ctx.reduce then 0.5 * ctx.stage else 1.4 * ctx.stage, 1.5)
			local fallback = (ctx.to - ctx.from).Unit
			VfxKit.animate(ctx.root, ctx.cue.duration, function(alpha)
				slither(body, crest, path, alpha, 0.028, size, fallback)
			end)
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
				for _, piece in body do
					piece.Transparency = 1
				end
				for _, piece in crest do
					piece.Transparency = 1
				end
			end)
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.05)
			crown(ctx, ctx.to, 6 + math.floor(2 * ctx.power), 0.55 * s, 2.4 * s, 0.5, 2.5)
			blaze(ctx, ctx.to, s, 24)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6.5 * s, 0.5)
			VfxKit.shake(0.2 * ctx.power, 0.3, ctx.reduce)
			-- The serpent coils round its prey, tightening, then crumbles into embers as the burn takes hold.
			local coil = fireBody(ctx, 16, 0.6 * s, ctx.to)
			local hold = if ctx.reduce then 0.25 else 0.6
			VfxKit.animate(ctx.root, hold, function(alpha)
				for i, bead in coil do
					local u = (i - 1) / #coil
					local angle = u * math.pi * 4 + (if ctx.reduce then 0 else alpha * 6)
					local radius = (1 - 0.45 * alpha) * s
					bead.CFrame = CFrame.new(
						ctx.to + Vector3.new(math.cos(angle) * radius, (u - 0.5) * 1.4 * s, math.sin(angle) * radius)
					)
				end
			end)
			task.delay(hold, function()
				for _, bead in coil do
					VfxKit.tween(bead, 0.3, { Size = bead.Size * 0.2, Transparency = 1 })
				end
				burst(ctx, CFrame.new(ctx.to), ctx.glow, {
					count = ctx.count(14),
					speed = NumberRange.new(2, 5),
					size = 0.3,
					life = 0.9,
					accel = UP * 4,
					fade = CHAR,
				})
			end)
		end,
	},
}

-- Ember: Kindle. A flame flickers in the hand; a smouldering cinder is lobbed over and catches at its target's feet.
looks.Kindle = {
	school = "Ember",
	life = 2,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local flame = VfxKit.mesh(ctx.root, "Flame", 0.5 * ctx.scale, ctx.color, CFrame.new(at))
			flame.Transparency = 0.15
			local base = flame.Size
			VfxKit.animate(ctx.root, draw, function(alpha)
				local flicker = if ctx.reduce
					then 1
					else 0.8 + 0.25 * math.sin(alpha * 40) + 0.15 * math.sin(alpha * 23)
				flame.Size = base * flicker * (0.6 + 0.4 * alpha)
				flame.CFrame = CFrame.new(at + UP * 0.2 * ctx.scale)
			end)
			task.delay(draw, function()
				VfxKit.tween(flame, 0.15, { Transparency = 1, Size = base * 0.3 })
				VfxKit.flash(ctx.root, at, ctx.glow, 1.1 * ctx.scale, 0.25, ctx.reduce)
				burst(ctx, CFrame.new(at), ctx.glow, {
					count = ctx.count(10),
					speed = NumberRange.new(3, 6),
					size = 0.2,
					life = 0.5,
					drag = 4,
					fade = ctx.color,
				})
			end)
		end,
		Projectile = function(ctx)
			local size = ctx.scale
			local cinder = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(CHAR, 0.25),
				Vector3.one * 0.55 * size,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			VfxKit.trail(cinder, ctx.color, 0.4 * size, 0.35, CHAR)
			local smoke = stream(ctx, cinder, SMOKE, 30, {
				count = 0,
				speed = NumberRange.new(0.2, 0.6),
				size = 0.9,
				life = 0.8,
				texture = T.Smoke,
				glow = 0,
				accel = UP * 1.5,
			})
			local fire = stream(ctx, cinder, ctx.color, 40, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 0.4,
				life = 0.3,
				texture = T.Fire,
				fade = CHAR,
			})
			LookKit.light(cinder, ctx.color, 6 * size, 1.5)
			fly(ctx, 2.4 * ctx.stage, function(frame, alpha)
				cinder.CFrame = frame * CFrame.Angles(alpha * 8, 0, 0)
			end)
			task.delay(ctx.cue.duration, function()
				smoke.Enabled, fire.Enabled = false, false
				cinder.Transparency = 1
				-- It catches: a pop of sparks and a ring of small flames round the target's feet.
				local s = ctx.scale
				VfxKit.flash(ctx.root, ctx.to, ctx.glow, 1.4 * s, 0.25, ctx.reduce)
				crown(ctx, ctx.ground + UP * 0.4 * s, 5, 0.35 * s, 1.2 * s, 0.6, 2)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 0.5, 3.5 * s, 0.4)
				burst(ctx, CFrame.new(ctx.to), ctx.glow, {
					count = ctx.count(12),
					speed = NumberRange.new(4, 9),
					size = 0.25,
					life = 0.5,
					drag = 4,
					accel = -UP * 10,
					fade = ctx.color,
				})
				VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.7)
			end)
		end,
	},
}

-- Ember: Inferno Wyrm. A ring of fire erupts round the caster; a great wyrm of flame dives on each enemy in turn, and
-- each strike throws up a pillar of fire.
local function divePath(ctx: Context): (number) -> Vector3
	local away = Vector3.new(ctx.from.X - ctx.to.X, 0, ctx.from.Z - ctx.to.Z)
	away = if away.Magnitude > 1e-3 then away.Unit else Vector3.zAxis
	local side = away:Cross(UP)
	local start = ctx.to + UP * 16 * ctx.stage + away * 8 * ctx.stage + side * 5 * ctx.stage
	local bend = ctx.to + UP * 12 * ctx.stage - side * 2 * ctx.stage
	local finish = ctx.ground
	return function(t: number): Vector3
		local u = 1 - t
		return start * (u * u) + bend * (2 * u * t) + finish * (t * t)
	end
end

looks.InfernoWyrm = {
	school = "Ember",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local s = ctx.scale
			local flames: { BasePart } = {}
			for i = 1, 8 do
				local angle = i * math.pi * 2 / 8
				local foot = ctx.ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 2.2 * s
				local flame = VfxKit.mesh(
					ctx.root,
					"Flame",
					0.3 * s,
					if i % 2 == 0 then ctx.glow else ctx.color,
					CFrame.new(foot - UP * 0.6 * s)
				)
				VfxKit.tween(
					flame,
					math.min(draw, 0.5),
					{ Size = VfxKit.MeshSizes.Flame * 0.9 * s, CFrame = CFrame.new(foot + UP * 0.5 * s) },
					Enum.EasingStyle.Back
				)
				flames[i] = flame
			end
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, s, 4 * s, draw + 0.3)
			burst(ctx, CFrame.new(ctx.ground), ctx.color, {
				count = ctx.count(30),
				speed = NumberRange.new(3, 6),
				size = 0.5,
				life = 1.2,
				texture = T.Fire,
				accel = UP * 4,
				spread = 15,
				fade = CHAR,
			})
			task.delay(draw, function()
				-- The ring whooshes up into the sky after the wyrm.
				for i, flame in flames do
					local angle = i * math.pi * 2 / 8
					local foot = ctx.ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 1.2 * s
					VfxKit.tween(flame, 0.35, { CFrame = CFrame.new(foot + UP * 6 * s), Transparency = 1 })
				end
				VfxKit.flash(ctx.root, at, ctx.glow, 1.4 * s, 0.35, ctx.reduce)
				VfxKit.shake(0.1 * ctx.power, 0.25, ctx.reduce)
			end)
		end,
		Strike = function(ctx)
			local size = ctx.scale
			local body = fireBody(ctx, 16, 0.9 * size, ctx.to + UP * 30)
			local crest = horns(ctx, 0.5 * size, ctx.to + UP * 30)
			VfxKit.trail(body[1], ctx.glow, 0.8 * size, 0.25, ctx.color)
			local fire = stream(ctx, body[1], ctx.color, 70, {
				count = 0,
				speed = NumberRange.new(0.5, 2),
				size = 0.7,
				life = 0.4,
				texture = T.Fire,
				fade = CHAR,
			})
			LookKit.light(body[1], ctx.glow, 14 * size, 2.5)
			local path = divePath(ctx)
			local gap = 0.035
			local tail = gap * (#body - 1)
			-- The head lands as the beat ends; the body follows it down into the eruption.
			VfxKit.animate(ctx.root, ctx.cue.duration * (1 + tail), function(alpha)
				slither(body, crest, path, alpha * (1 + tail), gap, size, -UP)
			end)
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
			end)
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 0.85)
			local floor = ctx.ground + UP * 0.2
			-- The pillar: tall flames shoot up out of the dais, stretching as they fade, inside a jet of fire.
			local stretch = Vector3.new(0.9, 3.2, 0.9)
			for k = 1, 3 do
				local size = (1.2 - k * 0.2) * s
				local turn = CFrame.Angles(0, k * 2.1, 0)
				local flame = VfxKit.mesh(
					ctx.root,
					"Flame",
					size,
					if k == 2 then ctx.glow:Lerp(WHITE, 0.3) else ctx.color,
					CFrame.new(floor + UP * 0.6 * size) * turn
				)
				VfxKit.tween(flame, 0.5 + k * 0.08, {
					Size = VfxKit.MeshSizes.Flame * stretch * size,
					CFrame = CFrame.new(floor + UP * (2.4 + k * 0.6) * s) * turn,
					Transparency = 1,
				}, Enum.EasingStyle.Quart)
			end
			burst(ctx, CFrame.new(floor), ctx.glow, {
				count = ctx.count(36),
				speed = NumberRange.new(14, 26),
				size = 1,
				life = 0.6,
				texture = T.Fire,
				spread = 12,
				drag = 2,
				fade = CHAR,
			})
			crown(ctx, floor + UP * 0.6 * s, 8, 0.7 * s, 2.6 * s, 0.55, 2.6)
			blaze(ctx, ctx.to, s, 30)
			VfxKit.ring(ctx.root, CFrame.new(floor), ctx.color, 1, 8 * s, 0.5)
			task.delay(0.08, function()
				VfxKit.ring(ctx.root, CFrame.new(floor), ctx.glow, 1, 5 * s, 0.4)
			end)
			VfxKit.shake(0.25 * ctx.power, 0.35, ctx.reduce)
		end,
	},
}

-- Ember: Stoke. The hand's flame is fanned three times; two flames spiral round each other to the ally and flare.
looks.Stoke = {
	school = "Ember",
	life = 2,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local flame = VfxKit.mesh(ctx.root, "Flame", 0.45 * ctx.scale, ctx.glow, CFrame.new(at))
			flame.Transparency = 0.1
			local base = flame.Size
			VfxKit.animate(ctx.root, draw, function(alpha)
				local fan = if ctx.reduce then 0 else math.max(0, math.sin(alpha * math.pi * 3)) ^ 2
				flame.Size = base * (0.7 + 0.6 * fan)
				flame.Color = ctx.color:Lerp(ctx.glow:Lerp(WHITE, 0.4), fan)
				flame.CFrame = CFrame.new(at + UP * 0.2 * ctx.scale)
			end)
			for k = 0, 2 do
				task.delay(draw * (k + 0.5) / 3, function()
					burst(ctx, CFrame.new(at), ctx.glow, {
						count = ctx.count(6),
						speed = NumberRange.new(2, 4),
						size = 0.2,
						life = 0.5,
						accel = UP * 4,
						spread = 40,
						fade = ctx.color,
					})
				end)
			end
			task.delay(draw, function()
				VfxKit.tween(flame, 0.15, { Transparency = 1, Size = base * 0.3 })
				VfxKit.flash(ctx.root, at, ctx.glow, 1.2 * ctx.scale, 0.25, ctx.reduce)
			end)
		end,
		Projectile = function(ctx)
			local size = ctx.scale
			local spark = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(WHITE, 0.5),
				Vector3.one * 0.35 * size,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			local twins: { BasePart } = {}
			for i = 1, 2 do
				local flame = VfxKit.mesh(
					ctx.root,
					"Flame",
					0.35 * size,
					if i == 1 then ctx.glow else ctx.color,
					CFrame.new(ctx.from)
				)
				VfxKit.trail(flame, ctx.glow, 0.25 * size, 0.25, ctx.color)
				twins[i] = flame
			end
			LookKit.light(spark, ctx.glow, 7 * size, 1.5)
			fly(ctx, 1.4, function(frame, alpha)
				spark.CFrame = frame
				local turn = if ctx.reduce then 0 else alpha * math.pi * 8
				for i, flame in twins do
					local angle = turn + i * math.pi
					flame.CFrame = frame
						* CFrame.new(math.cos(angle) * 0.55 * size, math.sin(angle) * 0.55 * size, 0)
						* CFrame.Angles(math.rad(90), 0, 0)
				end
			end)
			task.delay(ctx.cue.duration, function()
				spark.Transparency = 1
				for _, flame in twins do
					flame.Transparency = 1
				end
				VfxKit.flash(ctx.root, ctx.to, ctx.glow, 1.5 * size, 0.3, ctx.reduce)
				burst(ctx, CFrame.new(ctx.to), ctx.glow:Lerp(WHITE, 0.3), {
					count = ctx.count(12),
					speed = NumberRange.new(3, 6),
					size = 0.22,
					life = 0.5,
					drag = 3,
					fade = ctx.color,
				})
			end)
		end,
	},
}

-- Ember: Hearthfire. A little hearth glows at the caster's feet; a warm ember drifts over, and a ring of hearth flames
-- rises round the ally in a column of golden light.
looks.Hearthfire = {
	school = "Ember",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local s = ctx.scale
			for i = 1, 4 do
				local angle = i * math.pi / 2 + math.pi / 4
				local foot = ctx.ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 1.1 * s
				local flame =
					VfxKit.mesh(ctx.root, "Flame", 0.15 * s, if i % 2 == 0 then GOLD else ctx.glow, CFrame.new(foot))
				VfxKit.tween(flame, math.min(draw, 0.5), {
					Size = VfxKit.MeshSizes.Flame * 0.5 * s,
					CFrame = CFrame.new(foot + UP * 0.4 * s),
				}, Enum.EasingStyle.Back)
				task.delay(draw, function()
					VfxKit.tween(flame, 0.3, { Transparency = 1, CFrame = CFrame.new(foot + UP * 1.5 * s) })
				end)
			end
			burst(ctx, CFrame.new(ctx.ground), GOLD:Lerp(WHITE, 0.3), {
				count = ctx.count(14),
				speed = NumberRange.new(1, 2.5),
				size = 0.25,
				life = 1.2,
				accel = UP * 3,
				spread = 35,
				fade = ctx.glow,
			})
			task.delay(draw, function()
				VfxKit.flash(ctx.root, at, GOLD:Lerp(ctx.glow, 0.5), 1.3 * s, 0.3, ctx.reduce)
			end)
		end,
		Projectile = function(ctx)
			local size = ctx.scale
			local warm = GOLD:Lerp(ctx.glow, 0.4)
			local core = VfxKit.part(
				ctx.root,
				warm:Lerp(WHITE, 0.4),
				Vector3.one * 0.6 * size,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			local shell =
				VfxKit.part(ctx.root, warm, Vector3.one * 1.1 * size, CFrame.new(ctx.from), Enum.PartType.Ball)
			shell.Transparency = 0.6
			VfxKit.trail(core, warm, 0.6 * size, 0.4, ctx.color)
			local motes = stream(ctx, core, GOLD:Lerp(WHITE, 0.3), 40, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 0.2,
				life = 0.6,
				accel = UP * 2,
			})
			LookKit.light(core, warm, 8 * size, 1.5)
			fly(ctx, 2, function(frame)
				core.CFrame = frame
				shell.CFrame = frame
			end)
			task.delay(ctx.cue.duration, function()
				motes.Enabled = false
				core.Transparency, shell.Transparency = 1, 1
			end)
		end,
		Heal = function(ctx)
			local s = ctx.scale
			local center = ctx.ground + UP * 0.2
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 0.8)
			for i = 1, 8 do
				local angle = i * math.pi * 2 / 8
				local foot = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 1.7 * s
				local warm = ({ GOLD, ctx.glow, ctx.color })[i % 3 + 1]
				local flame = VfxKit.mesh(ctx.root, "Flame", 0.2 * s, warm, CFrame.new(foot - UP * 0.5 * s))
				VfxKit.tween(flame, 0.35, {
					Size = VfxKit.MeshSizes.Flame * 0.85 * s,
					CFrame = CFrame.new(foot + UP * 0.65 * s),
				}, Enum.EasingStyle.Back)
				task.delay(0.55, function()
					VfxKit.tween(flame, 0.45, {
						Size = VfxKit.MeshSizes.Flame * 0.3 * s,
						CFrame = CFrame.new(foot + UP * 2 * s),
						Transparency = 1,
					})
				end)
			end
			VfxKit.flash(ctx.root, ctx.to, GOLD:Lerp(WHITE, 0.3), 1.8 * s, 0.5, ctx.reduce)
			VfxKit.ring(ctx.root, CFrame.new(center), GOLD, 1, 5 * s, 0.8)
			burst(ctx, CFrame.new(center), GOLD:Lerp(WHITE, 0.4), {
				count = ctx.count(math.floor(24 * ctx.power)),
				speed = NumberRange.new(2, 5),
				size = 0.3,
				life = 1.3,
				accel = UP * 4,
				spread = 30,
				drag = 1,
				fade = ctx.glow,
			})
			burst(ctx, CFrame.new(center), HEALTH:Lerp(WHITE, 0.3), {
				count = ctx.count(8),
				speed = NumberRange.new(2, 4),
				size = 0.25,
				life = 1.2,
				accel = UP * 4,
				spread = 25,
			})
		end,
	},
}

-- Ember: Wildfire Mark. A ring of fire closes in front of the hand; a burning dart flies true and brands the target
-- with a flaring ring (the mark's brackets then close in).
looks.WildfireMark = {
	school = "Ember",
	life = 2,
	beats = {
		Rune = function(ctx)
			local at, frame = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local face = CFrame.lookAt(at, at + frame.LookVector) * CFrame.Angles(math.rad(90), 0, 0)
			local ring = VfxKit.ring(ctx.root, face, ctx.color, 1.6 * ctx.scale, 0.3 * ctx.scale, draw)
			local points: { BasePart } = {}
			for i = 1, 4 do
				points[i] = VfxKit.mesh(ctx.root, "Flame", 0.3 * ctx.scale, ctx.glow, face)
			end
			VfxKit.animate(ctx.root, draw, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 5
				local radius = 1.6 * ctx.scale * (1 - alpha * 0.8)
				ring.CFrame = face * CFrame.Angles(0, spin, 0)
				for i, point in points do
					local angle = spin + i * math.pi / 2
					-- Each flame points in toward the middle.
					point.CFrame = face
						* CFrame.Angles(0, angle, 0)
						* CFrame.new(radius, 0, 0)
						* CFrame.Angles(0, 0, math.rad(90))
				end
			end)
			task.delay(draw, function()
				for _, point in points do
					VfxKit.tween(point, 0.12, { Transparency = 1 })
				end
				VfxKit.flash(ctx.root, at, ctx.glow, 1.2 * ctx.scale, 0.25, ctx.reduce)
			end)
		end,
		Projectile = function(ctx)
			local size = ctx.scale
			local dart = VfxKit.mesh(ctx.root, "Lance", 0.45 * size, ctx.glow:Lerp(WHITE, 0.3), CFrame.new(ctx.from))
			VfxKit.trail(dart, ctx.glow, 0.5 * size, 0.2, ctx.color)
			local fire = stream(ctx, dart, ctx.color, 50, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 0.45,
				life = 0.3,
				texture = T.Fire,
				fade = CHAR,
			})
			LookKit.light(dart, ctx.glow, 7 * size, 1.5)
			fly(ctx, 0.2, function(frame, alpha)
				dart.CFrame = frame * CFrame.Angles(0, 0, if ctx.reduce then 0 else alpha * 14)
			end, "accelerate")
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
				dart.Transparency = 1
			end)
		end,
		Impact = function(ctx)
			local s = ctx.scale * ctx.cue.scale
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.5)
			-- The brand faces the camera so it reads from any seat.
			local camera = workspace.CurrentCamera
			local eye = if camera then camera.CFrame.Position else ctx.from
			local face = CFrame.lookAt(ctx.to, eye) * CFrame.Angles(math.rad(90), 0, 0)
			VfxKit.ring(ctx.root, face, ctx.glow, 0.4 * s, 2.6 * s, 0.35)
			task.delay(0.05, function()
				VfxKit.ring(ctx.root, face, ctx.color, 0.3 * s, 1.8 * s, 0.4)
			end)
			for i = 1, 4 do
				local angle = i * math.pi / 2 + math.pi / 4
				local from = face
					* CFrame.Angles(0, angle, 0)
					* CFrame.new(2.2 * s, 0, 0)
					* CFrame.Angles(0, 0, math.rad(90))
				local flame = VfxKit.mesh(ctx.root, "Flame", 0.5 * s, ctx.glow, from)
				VfxKit.tween(flame, 0.3, {
					CFrame = face
						* CFrame.Angles(0, angle, 0)
						* CFrame.new(0.9 * s, 0, 0)
						* CFrame.Angles(0, 0, math.rad(90)),
					Size = VfxKit.MeshSizes.Flame * 0.25 * s,
					Transparency = 1,
				}, Enum.EasingStyle.Quart)
			end
			VfxKit.flash(ctx.root, ctx.to, ctx.glow, 2 * s, 0.3, ctx.reduce)
			burst(ctx, CFrame.new(ctx.to), ctx.glow, {
				count = ctx.count(14),
				speed = NumberRange.new(6, 12),
				size = 0.7,
				life = 0.4,
				texture = T.Fire,
				drag = 5,
				fade = ctx.color,
			})
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 4.5 * s, 0.4)
			VfxKit.shake(0.12 * ctx.power, 0.25, ctx.reduce)
		end,
	},
}

-- Ember: Kindled Heart. An ember beats like a heart in the hand, floats over to the ally still beating, and sinks in
-- with a warm pulse (the regrowth glow then settles in).
local function heartbeat(alpha: number, beats: number): number
	return math.max(0, math.sin(alpha * math.pi * 2 * beats)) ^ 3
end

looks.KindledHeart = {
	school = "Ember",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local s = ctx.scale
			local warm = GOLD:Lerp(ctx.glow, 0.5)
			local core =
				VfxKit.part(ctx.root, warm:Lerp(WHITE, 0.4), Vector3.one * 0.4 * s, CFrame.new(at), Enum.PartType.Ball)
			local shell = VfxKit.part(ctx.root, ctx.color, Vector3.one * 0.8 * s, CFrame.new(at), Enum.PartType.Ball)
			shell.Transparency = 0.55
			VfxKit.animate(ctx.root, draw, function(alpha)
				local beat = if ctx.reduce then 0 else heartbeat(alpha, 2)
				core.Size = Vector3.one * 0.4 * s * (1 + 0.4 * beat)
				shell.Size = Vector3.one * 0.8 * s * (1 + 0.35 * beat)
			end)
			task.delay(draw, function()
				core.Transparency, shell.Transparency = 1, 1
				VfxKit.flash(ctx.root, at, warm, 1.2 * s, 0.3, ctx.reduce)
			end)
			burst(ctx, CFrame.new(at), GOLD:Lerp(WHITE, 0.3), {
				count = ctx.count(10),
				speed = NumberRange.new(0.5, 1.5),
				size = 0.2,
				life = 1,
				accel = UP * 2,
			})
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local warm = GOLD:Lerp(ctx.glow, 0.5)
			local core = VfxKit.part(
				ctx.root,
				warm:Lerp(WHITE, 0.4),
				Vector3.one * 0.5 * s,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			local shell =
				VfxKit.part(ctx.root, ctx.color, Vector3.one * 1 * s, CFrame.new(ctx.from), Enum.PartType.Ball)
			shell.Transparency = 0.55
			VfxKit.trail(core, warm, 0.5 * s, 0.5, ctx.color)
			LookKit.light(core, warm, 8 * s, 1.5)
			fly(ctx, 2.6 * ctx.stage, function(frame, alpha)
				local beat = if ctx.reduce then 0 else heartbeat(alpha, 2)
				core.CFrame, shell.CFrame = frame, frame
				core.Size = Vector3.one * 0.5 * s * (1 + 0.35 * beat)
				shell.Size = Vector3.one * 1 * s * (1 + 0.3 * beat)
			end)
			task.delay(ctx.cue.duration, function()
				core.Transparency, shell.Transparency = 1, 1
				VfxKit.flash(ctx.root, ctx.to, warm, 1.6 * s, 0.4, ctx.reduce)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), warm, 0.5, 3.5 * s, 0.6)
				burst(ctx, CFrame.new(ctx.to), GOLD:Lerp(WHITE, 0.3), {
					count = ctx.count(14),
					speed = NumberRange.new(2, 4),
					size = 0.25,
					life = 0.9,
					drag = 2,
					fade = ctx.glow,
				})
			end)
		end,
	},
}

-- Ember: Phoenix Rite. Feathers of flame whirl up round the caster; a phoenix beats its wings over the arena and
-- dives into the fallen ally's dais (the rebirth pillar rises after it).
local DIHEDRAL = math.rad(22) -- wings held a little up, so their faces catch the camera

local function wing(ctx: Context, scale: number): { BasePart }
	local feathers = {}
	for j = 1, 4 do
		local color = ({ ctx.glow, ctx.color, GOLD, ctx.color })[j]
		feathers[j] = VfxKit.mesh(ctx.root, "Petal", scale * (1.25 - j * 0.15), color, CFrame.new(ctx.from))
	end
	return feathers
end

looks.PhoenixRite = {
	school = "Ember",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local s = ctx.scale
			local feathers: { BasePart } = {}
			for i = 1, 8 do
				feathers[i] = VfxKit.mesh(
					ctx.root,
					"Petal",
					0.7 * s,
					if i % 2 == 0 then ctx.glow else ctx.color,
					CFrame.new(ctx.ground)
				)
			end
			VfxKit.animate(ctx.root, draw + 0.2, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 7
				for i, feather in feathers do
					local angle = spin + i * math.pi / 4
					local height = (0.3 + alpha * 4 + (i % 2) * 0.6) * s
					local radius = (1.8 - alpha * 0.6) * s
					local spot = ctx.ground + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
					feather.CFrame = CFrame.lookAt(spot, spot + Vector3.new(-math.sin(angle), 0.6, math.cos(angle)))
					feather.Transparency = alpha ^ 3
				end
			end)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, s, 3.5 * s, draw + 0.4)
			burst(ctx, CFrame.new(ctx.ground), ctx.glow, {
				count = ctx.count(18),
				speed = NumberRange.new(2, 4),
				size = 0.45,
				life = 1.1,
				texture = T.Fire,
				accel = UP * 5,
				spread = 30,
				fade = CHAR,
			})
			task.delay(draw, function()
				VfxKit.flash(ctx.root, at, ctx.glow:Lerp(WHITE, 0.3), 1.8 * s, 0.35, ctx.reduce)
			end)
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local body = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(WHITE, 0.35),
				Vector3.one * 0.9 * s,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			local head = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(WHITE, 0.5),
				Vector3.one * 0.55 * s,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			local crest = VfxKit.mesh(ctx.root, "Flame", 0.35 * s, ctx.color, CFrame.new(ctx.from))
			local wings = { wing(ctx, 1.4 * s), wing(ctx, 1.4 * s) }
			local tail: { BasePart } = {}
			for k = 1, 3 do
				tail[k] = VfxKit.mesh(
					ctx.root,
					"Flame",
					(0.9 - k * 0.15) * s,
					if k == 2 then ctx.glow else ctx.color,
					CFrame.new(ctx.from)
				)
			end
			VfxKit.trail(body, ctx.glow, 0.9 * s, 0.35, ctx.color)
			local fire = stream(ctx, body, ctx.color, 60, {
				count = 0,
				speed = NumberRange.new(0.5, 1.5),
				size = 0.6,
				life = 0.4,
				texture = T.Fire,
				fade = CHAR,
			})
			LookKit.light(body, ctx.glow, 14 * s, 2.5)
			-- High over the arena, then down into the fallen ally's dais.
			local from, finish = ctx.from, ctx.ground + UP * 0.6 * s
			local top = from:Lerp(finish, 0.5) + UP * 7 * ctx.stage
			local function path(t: number): Vector3
				local u = 1 - t
				return from * (u * u) + top * (2 * u * t) + finish * (t * t)
			end
			local fallback = (finish - from).Unit
			VfxKit.animate(ctx.root, ctx.cue.duration, function(alpha)
				local frame = LookKit.along(path, alpha, fallback)
				body.CFrame = frame
				head.CFrame = frame * CFrame.new(0, 0.25 * s, -0.55 * s)
				crest.CFrame = head.CFrame * CFrame.new(0, 0.2 * s, 0.15 * s) * CFrame.Angles(math.rad(60), 0, 0)
				local flap = if ctx.reduce then 0 else math.sin(alpha * math.pi * 6) * math.rad(45)
				for side, feathers in { wings[1], wings[2] } do
					local sign = if side == 1 then -1 else 1
					for j, feather in feathers do
						local length = feather.Size.Z
						local sweep = math.rad(80 + (j - 1) * 22)
						feather.CFrame = frame
							* CFrame.Angles(0, 0, sign * (flap + DIHEDRAL))
							* CFrame.Angles(0, -sign * sweep, 0)
							* CFrame.new(0, 0, -(0.2 * s + length / 2))
					end
				end
				for k, flame in tail do
					flame.CFrame = frame * CFrame.new(0, 0, (0.5 + k * 0.55) * s) * CFrame.Angles(math.rad(90), 0, 0)
				end
			end)
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
				local feathers: { BasePart } = {}
				for _, list in wings do
					for _, feather in list do
						table.insert(feathers, feather)
					end
				end
				for _, flame in tail do
					flame.Transparency = 1
				end
				body.Transparency, head.Transparency, crest.Transparency = 1, 1, 1
				-- It bursts into feathers as it lands.
				LookKit.scatter(finish, feathers, 4 * s, 0.7)
				VfxKit.flash(ctx.root, finish, ctx.glow:Lerp(WHITE, 0.3), 2.4 * s, 0.4, ctx.reduce)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.glow, 1, 6 * s, 0.5)
				VfxKit.sound(ctx.root, "SfxEmberBlast", finish, 1.2)
			end)
		end,
	},
}

-- Ember: Purifying Flame. A pale flame flares in the hand and a wave of white fire washes across the whole team,
-- rising round each ally (the cleanse and the boost land after it).
looks.PurifyingFlame = {
	school = "Ember",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local pale = ctx.glow:Lerp(WHITE, 0.6)
			local flame = VfxKit.mesh(ctx.root, "Flame", 0.3 * ctx.scale, pale, CFrame.new(at))
			VfxKit.tween(
				flame,
				draw,
				{ Size = VfxKit.MeshSizes.Flame * 0.7 * ctx.scale, CFrame = CFrame.new(at + UP * 0.3 * ctx.scale) }
			)
			burst(ctx, CFrame.new(at), GOLD:Lerp(WHITE, 0.6), {
				count = ctx.count(14),
				speed = NumberRange.new(1, 2.5),
				size = 0.25,
				life = 1,
				accel = UP * 3,
			})
			task.delay(draw, function()
				VfxKit.tween(flame, 0.15, { Transparency = 1 })
				VfxKit.flash(ctx.root, at, pale, 1.5 * ctx.scale, 0.3, ctx.reduce)
			end)
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local pale = ctx.glow:Lerp(WHITE, 0.6)
			local start = ctx.ground
			if ctx.cue.fromId then
				start = ArenaView.groundPoint(ctx.view, ctx.cue.fromId) or start
			end
			local spots: { Vector3 } = {}
			local farthest = 1
			for _, id in LookKit.teamOf(ctx) do
				local spot = ArenaView.groundPoint(ctx.view, id)
				if spot then
					table.insert(spots, spot)
					farthest = math.max(farthest, (spot - start).Magnitude)
				end
			end
			-- The wave sweeps out from the caster and lights each ally as it reaches them.
			VfxKit.ring(ctx.root, CFrame.new(start + UP * 0.25), pale, s, farthest + 2 * s, ctx.cue.duration + 0.2)
			for _, spot in spots do
				local wait = ctx.cue.duration * 0.8 * (spot - start).Magnitude / farthest
				task.delay(wait, function()
					VfxKit.ring(ctx.root, CFrame.new(spot + UP * 0.2), GOLD:Lerp(WHITE, 0.5), 0.5, 3 * s, 0.5)
					crown(ctx, spot + UP * 0.3 * s, 6, 0.45 * s, 1.1 * s, 0.6, 2.4, { pale, GOLD:Lerp(WHITE, 0.4) })
					VfxKit.flash(ctx.root, spot + UP * 2 * s, pale, 1.3 * s, 0.4, ctx.reduce)
					burst(ctx, CFrame.new(spot), pale, {
						count = ctx.count(10),
						speed = NumberRange.new(2, 4),
						size = 0.25,
						life = 0.9,
						accel = UP * 4,
						spread = 25,
					})
				end)
			end
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 1.2)
		end,
	},
}

return looks
