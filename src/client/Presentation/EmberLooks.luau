--!strict
-- Ember's signature looks (A: VFX overhaul; batch 1). Owner: A.
-- Ember is fire that spreads and lingers: flames that coil, dive and crown on impact, ground left scorched and
-- glowing, firelight that flickers as it dies, smoke and embers that hang in the air. Its support spells burn a
-- hearth's warm gold. A status that lands after a beat (a burn, a boost, a mark, regrowth, the rebirth pillar, a
-- cleanse) keeps its own look (StatusVisuals) and plays right after these beats, so a look shows the spell, not the
-- status; only spells that burn leave flames licking at their target.

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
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
local DARK = Color3.fromRGB(28, 14, 10) -- char gone cold
local SMOKE = Color3.fromRGB(60, 40, 35)
local ASH = Color3.fromRGB(150, 140, 135)
local EYE = Color3.fromRGB(70, 14, 0) -- a creature's eyes: dark coals in a bright head
local HEART = Color3.fromRGB(225, 50, 45) -- Kindled Heart: a red heart (lerped toward the gold glow it read as yellow)
local GRIME = Color3.fromRGB(70, 50, 90) -- what Purifying Flame burns away
local HAZE = Color3.fromRGB(95, 80, 74) -- thinner smoke, for columns and clouds that hang in view
local ROLL_OUT = math.rad(35)
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder's axis upright, for discs on the ground
local DAIS_TOP = ArenaBlueprint.DaisRadius - 0.2 -- discs and flames on the ground stay on the dais

local looks: { [string]: Look } = {}

-- How big a hit lands. A visual's scale was sized for the plain template effects; a look already grows with power
-- (the spell's cost), so the scale only nudges it (seen in Studio: at Inferno's 2.2 a strike swallowed the row).
local function hit(ctx: Context): number
	return ctx.scale * math.clamp(ctx.cue.scale, 0.8, 1.2)
end

-- Where the camera is, for brands, rings and hearts that should read face-on from any seat.
local function eyeOf(ctx: Context): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else ctx.from + Vector3.new(0, 10, -30)
end

-- A frame at `at` whose up faces the camera (a ring on it is a full circle on screen).
local function facing(ctx: Context, at: Vector3): CFrame
	return CFrame.lookAt(at, eyeOf(ctx)) * CFrame.Angles(math.rad(90), 0, 0)
end

-- Pieces done with their part: hidden now (unless `hide` is false, for pieces still fading) and removed once their
-- trails and particles have faded, so a long look doesn't hold its share of the part budget.
local function retire(pieces: { BasePart }, after: number, hide: boolean?)
	if hide ~= false then
		for _, piece in pieces do
			piece.Transparency = 1
		end
	end
	task.delay(after, function()
		for _, piece in pieces do
			piece:Destroy()
		end
	end)
end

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
	local flames: { BasePart } = {}
	for i = 1, count do
		local angle = i * math.pi * 2 / count
		local tilt = CFrame.Angles(0, angle, 0) * CFrame.Angles(0, 0, ROLL_OUT)
		local flame = VfxKit.mesh(ctx.root, "Flame", size, pair[i % #pair + 1], CFrame.new(at) * tilt)
		VfxKit.tween(flame, seconds, {
			Size = VfxKit.MeshSizes.Flame * size * grow,
			CFrame = CFrame.new(at + Vector3.new(math.cos(angle), 0.8, math.sin(angle)) * reach) * tilt,
			Transparency = 1,
		})
		flames[i] = flame
	end
	retire(flames, seconds + 0.05, false)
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

-- Motes streak in from all round to `at` over `seconds`: the charge before a cast lets go. Reduce motion skips it.
local function gather(ctx: Context, at: Vector3, color: Color3, count: number, seconds: number)
	if ctx.reduce then
		return
	end
	local rng = Random.new()
	local reach = 2.4 * ctx.scale
	local motes: { BasePart } = {}
	for i = 1, count do
		local start = at + rng:NextUnitVector() * reach * rng:NextNumber(0.7, 1)
		local mote = VfxKit.part(ctx.root, color, Vector3.one * 0.14 * ctx.scale, CFrame.new(start), Enum.PartType.Ball)
		mote.Transparency = 1
		VfxKit.trail(mote, color, 0.1 * ctx.scale, 0.15, ctx.color)
		motes[i] = mote
		local wait = seconds * 0.5 * (i - 1) / count
		task.delay(wait, function()
			mote.Transparency = 0
			VfxKit.tween(mote, math.max(seconds - wait, 0.1), {
				CFrame = CFrame.new(at),
				Transparency = 1,
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end)
	end
	retire(motes, seconds + 0.25, false)
end

-- A disc of glowing ground at `at` (a dais top): it spreads, turns from `colors[1]` to `colors[2]` and then to
-- `colors[3]` as it fades. Scorched ground cools to char; a hearth's glow just fades.
local function pool(ctx: Context, at: Vector3, radius: number, seconds: number, colors: { Color3 }, clear: number?)
	local r = math.min(radius, DAIS_TOP)
	local disc = VfxKit.part(
		ctx.root,
		colors[1],
		Vector3.new(0.06, r * 0.8, r * 0.8),
		CFrame.new(at + UP * 0.05) * FLAT,
		Enum.PartType.Cylinder
	)
	disc.Transparency = clear or 0.15
	VfxKit.tween(disc, 0.25, { Size = Vector3.new(0.06, r * 2, r * 2) }, Enum.EasingStyle.Quart)
	VfxKit.tween(disc, seconds * 0.4, { Color = colors[2] })
	task.delay(seconds * 0.4, function()
		VfxKit.tween(disc, seconds * 0.6, { Color = colors[3], Transparency = 1 })
	end)
	retire({ disc }, seconds + 0.05, false)
end

-- Ground scorched where fire hit: glowing, then char, then gone.
local function scorch(ctx: Context, radius: number, seconds: number)
	pool(ctx, ctx.ground, radius, seconds, { ctx.glow, CHAR, DARK })
end

-- Firelight that lingers where fire hit, flickering as it dies away (steady with reduce motion).
local function afterglow(ctx: Context, at: Vector3, color: Color3, range: number, brightness: number, seconds: number)
	local holder = VfxKit.part(ctx.root, color, Vector3.one * 0.2, CFrame.new(at))
	holder.Transparency = 1
	local light = LookKit.light(holder, color, range, brightness)
	local seed = math.random() * 100
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local flicker = if ctx.reduce then 1 else 0.75 + 0.5 * math.noise(seed, alpha * seconds * 9)
		light.Brightness = brightness * (1 - alpha) ^ 1.5 * flicker
	end)
	retire({ holder }, seconds + 0.05, false)
end

-- Smoke that hangs in view: see-through from the start, so a column or a cloud reads as haze, not a blot (seen in
-- Studio: at full strength the wyrm's smoke was a dark blob).
local function haze(emitter: ParticleEmitter): ParticleEmitter
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	return emitter
end

-- Embers that drift up and hang in the air after the fire.
local function embers(ctx: Context, at: Vector3, count: number)
	burst(ctx, CFrame.new(at), ctx.glow:Lerp(GOLD, 0.3), {
		count = ctx.count(count),
		speed = NumberRange.new(1, 3),
		size = 0.26,
		life = 1.8,
		accel = UP * 1.5,
		spread = 70,
		drag = 0.8,
		spin = 90,
		fade = CHAR,
	})
end

-- A projectile's light breathes like a real flame (steady with reduce motion).
local function flicker(ctx: Context, light: PointLight, seconds: number)
	if ctx.reduce then
		return
	end
	local base = light.Brightness
	local seed = math.random() * 100
	VfxKit.animate(ctx.root, seconds, function(alpha)
		light.Brightness = base * (0.8 + 0.4 * math.noise(seed, alpha * seconds * 10))
	end)
end

-- A white-hot thread inside a projectile's trail.
local function hotTrail(ctx: Context, part: BasePart, width: number, life: number)
	VfxKit.trail(part, ctx.glow:Lerp(WHITE, 0.6), width, life, ctx.glow)
end

-- A trail from the tip of a feather or dart (its -Z end) instead of its middle.
local function tipTrail(part: BasePart, color: Color3, width: number, life: number, fade: Color3)
	local trail = VfxKit.trail(part, color, width, life, fade)
	local a0, a1 = trail.Attachment0 :: Attachment, trail.Attachment1 :: Attachment
	a0.Position += Vector3.new(0, 0, -part.Size.Z / 2)
	a1.Position += Vector3.new(0, 0, -part.Size.Z / 2)
end

-- A flat ring that climbs from `at` to `height` above it, narrowing as it fades: fire or power rising.
local function climb(ctx: Context, at: Vector3, color: Color3, radius: number, height: number, seconds: number)
	local unit = VfxKit.MeshSizes.Ring.X / 2
	local ring = VfxKit.mesh(ctx.root, "Ring", radius / unit, color, CFrame.new(at))
	ring.Transparency = 0.1
	VfxKit.tween(ring, seconds, {
		CFrame = CFrame.new(at + UP * height),
		Size = VfxKit.MeshSizes.Ring * (radius * 0.35 / unit),
		Transparency = 1,
	})
	retire({ ring }, seconds + 0.05, false)
end

-- Small flames that spring up round `at` (a dais top) and keep burning, flickering, for `seconds` before dying down:
-- the fire has caught.
local function lick(ctx: Context, at: Vector3, count: number, size: number, reach: number, seconds: number)
	local r = math.min(reach, DAIS_TOP - 0.3)
	local seed = math.random() * 100
	local flames: { BasePart } = {}
	local tall: { Vector3 } = {}
	for i = 1, count do
		flames[i] =
			VfxKit.mesh(ctx.root, "Flame", size * 0.1, if i % 2 == 0 then ctx.glow else ctx.color, CFrame.new(at))
		tall[i] = VfxKit.MeshSizes.Flame * size * (0.8 + 0.4 * ((i * 7) % 5) / 4)
	end
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local rise = math.max(math.min(alpha * 6, 1), 0.05)
		local fade = math.clamp((alpha - 0.6) / 0.4, 0, 1)
		for i, flame in flames do
			local angle = i * math.pi * 2 / count + 0.4
			local foot = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * r
			local f = if ctx.reduce then 1 else 0.75 + 0.5 * math.noise(seed + i * 3.1, alpha * seconds * 8)
			local grown = tall[i] * rise * f * (1 - 0.6 * fade)
			flame.Size = grown
			flame.CFrame = CFrame.new(foot + UP * grown.Y * 0.45) * CFrame.Angles(0, angle, 0)
			flame.Transparency = 0.1 + 0.9 * fade
		end
	end)
	retire(flames, seconds + 0.05, false)
end

-- A body of glowing beads, head first and biggest, for the serpent, the wyrm and the coil.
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

-- A creature of fire for the serpent and the wyrm: a body of beads, flame fins along its back, horns and dark eyes.
type Creature = {
	body: { BasePart },
	fins: { { part: BasePart, bead: number, size: Vector3 } },
	horns: { BasePart },
	eyes: { BasePart },
	size: number, -- the head's width
	seed: number,
}

local function creature(ctx: Context, count: number, size: number, at: Vector3): Creature
	local fins: { { part: BasePart, bead: number, size: Vector3 } } = {}
	for i = 3, count - 2, 3 do
		local k = 1 - (i - 1) / count * 0.7
		local fin =
			VfxKit.mesh(ctx.root, "Flame", 0.95 * size * k, if i % 2 == 0 then ctx.color else ctx.glow, CFrame.new(at))
		fin.Transparency = 0.1 + 0.4 * (i - 1) / count
		table.insert(fins, { part = fin, bead = i, size = fin.Size })
	end
	local horns: { BasePart }, eyes: { BasePart } = {}, {}
	for k = 1, 2 do
		horns[k] = VfxKit.mesh(ctx.root, "Flame", 0.56 * size, ctx.glow, CFrame.new(at))
		eyes[k] = VfxKit.part(ctx.root, EYE, Vector3.one * 0.2 * size, CFrame.new(at), Enum.PartType.Ball)
	end
	return {
		body = fireBody(ctx, count, size, at),
		fins = fins,
		horns = horns,
		eyes = eyes,
		size = size,
		seed = math.random() * 100,
	}
end

local function piecesOf(c: Creature): { BasePart }
	local pieces = table.clone(c.body)
	for _, fin in c.fins do
		table.insert(pieces, fin.part)
	end
	for k = 1, 2 do
		table.insert(pieces, c.horns[k])
		table.insert(pieces, c.eyes[k])
	end
	return pieces
end

-- Moves a creature along `path` with its head at `t` and each bead `gap` behind the last; pieces past the path's end
-- are gone (into the target or the ground). Its fins ride its back, leaning into the wind and flickering; its horns
-- sweep back from the head.
local function slither(
	c: Creature,
	path: (number) -> Vector3,
	t: number,
	gap: number,
	fallback: Vector3,
	reduce: boolean
)
	local count = #c.body
	for i, bead in c.body do
		local u = t - (i - 1) * gap
		bead.CFrame = CFrame.new(path(math.clamp(u, 0, 1)))
		if u > 1 then
			bead.Transparency = 1
		end
	end
	for _, fin in c.fins do
		local u = t - (fin.bead - 1) * gap
		local k = 1 - (fin.bead - 1) / count * 0.7
		local frame = LookKit.along(path, math.clamp(u, 0, 1), fallback)
		fin.part.CFrame = frame * CFrame.new(0, 0.75 * c.size * k, 0) * CFrame.Angles(math.rad(35), 0, 0)
		if not reduce then
			fin.part.Size = fin.size * (0.8 + 0.4 * math.noise(c.seed + fin.bead, t * 14))
		end
		if u > 1 then
			fin.part.Transparency = 1
		end
	end
	local head = LookKit.along(path, math.clamp(t, 0, 1), fallback)
	local s = c.size
	for k = 1, 2 do
		local side = if k == 1 then -1 else 1
		c.horns[k].CFrame = head
			* CFrame.new(side * 0.375 * s, 0.375 * s, 0.19 * s)
			* CFrame.Angles(math.rad(70), 0, math.rad(side * 25))
		c.eyes[k].CFrame = head * CFrame.new(side * 0.24 * s, 0.16 * s, -0.26 * s)
		if t > 1 then
			c.horns[k].Transparency, c.eyes[k].Transparency = 1, 1
		end
	end
end

-- Ember: Cinder Bolt. Sparks streak into the hand; a comet of flame bursts into a crown of fire and leaves the ground
-- scorched.
looks.CinderBolt = {
	school = "Ember",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = ctx.cue.drawSeconds or 0
			gather(ctx, at, ctx.glow:Lerp(WHITE, 0.3), 6, math.max(draw, 0.2))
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
			hotTrail(ctx, core, 0.45 * size, 0.15)
			local fire = stream(ctx, core, ctx.color, 70, {
				count = 0,
				speed = NumberRange.new(0.5, 1.5),
				size = 0.8,
				life = 0.35,
				texture = T.Fire,
				fade = CHAR,
			})
			flicker(ctx, LookKit.light(core, ctx.glow, 10 * size, 2), ctx.cue.duration)
			fly(ctx, 1.2, function(frame, alpha)
				core.CFrame = frame
				shell.CFrame = frame * CFrame.Angles(0, 0, alpha * 12)
				tail.CFrame = frame * CFrame.new(0, 0, 1.1 * size) * CFrame.Angles(math.rad(90), 0, 0)
			end)
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
				retire({ core, shell, tail }, 0.5)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.3)
			crown(ctx, ctx.to, 5 + math.floor(2 * ctx.power), 0.6 * s, 2.2 * s, 0.45, 2.5)
			blaze(ctx, ctx.to, s, 26)
			VfxKit.ring(ctx.root, facing(ctx, ctx.to), ctx.glow:Lerp(WHITE, 0.5), 0.3 * s, 2.4 * s, 0.22)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6 * s, 0.45)
			scorch(ctx, 1.5 * s, 1.5)
			afterglow(ctx, ctx.to, ctx.glow, 10 * s, 3, 1.2)
			embers(ctx, ctx.to, 10)
			VfxKit.shake(0.18 * ctx.power, 0.3, ctx.reduce)
		end,
	},
}

-- Ember: Flame Serpent. Flames spiral up the caster; a finned serpent of fire slithers across, bites, and coils round
-- its prey, then crumbles into embers as the burn takes hold.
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
			local serpent = creature(ctx, 16, 0.8 * size, ctx.from)
			local head = serpent.body[1]
			VfxKit.trail(head, ctx.glow, 0.7 * size, 0.3, ctx.color)
			hotTrail(ctx, head, 0.25 * size, 0.18)
			local fire = stream(ctx, head, ctx.color, 60, {
				count = 0,
				speed = NumberRange.new(0.5, 1.5),
				size = 0.6,
				life = 0.4,
				texture = T.Fire,
				fade = CHAR,
			})
			-- Smoke curls off its body.
			local smoke = stream(ctx, serpent.body[10], SMOKE, 18, {
				count = 0,
				speed = NumberRange.new(0.2, 0.6),
				size = 0.8,
				life = 0.8,
				texture = T.Smoke,
				glow = 0,
				accel = UP * 1.5,
			})
			flicker(ctx, LookKit.light(head, ctx.glow, 10 * size, 2), ctx.cue.duration)
			local path = serpentPath(ctx, if ctx.reduce then 0.5 * ctx.stage else 1.4 * ctx.stage, 1.5)
			local fallback = (ctx.to - ctx.from).Unit
			VfxKit.animate(ctx.root, ctx.cue.duration, function(alpha)
				slither(serpent, path, alpha, 0.028, fallback, ctx.reduce)
			end)
			task.delay(ctx.cue.duration, function()
				fire.Enabled, smoke.Enabled = false, false
				retire(piecesOf(serpent), 0.9)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.05)
			crown(ctx, ctx.to, 6 + math.floor(2 * ctx.power), 0.55 * s, 2.4 * s, 0.5, 2.5)
			blaze(ctx, ctx.to, s, 24)
			VfxKit.ring(ctx.root, facing(ctx, ctx.to), ctx.glow:Lerp(WHITE, 0.5), 0.4 * s, 2.8 * s, 0.25)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6.5 * s, 0.5)
			scorch(ctx, 2 * s, 1.8)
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
				retire(coil, 0.35, false)
				VfxKit.flash(ctx.root, ctx.to, ctx.glow, 1.6 * s, 0.25, ctx.reduce)
				burst(ctx, CFrame.new(ctx.to), ctx.glow, {
					count = ctx.count(14),
					speed = NumberRange.new(2, 5),
					size = 0.3,
					life = 0.9,
					accel = UP * 4,
					fade = CHAR,
				})
				lick(ctx, ctx.ground, 5, 0.45 * s, 0.9 * s, 1.1)
				afterglow(ctx, ctx.to, ctx.glow, 10 * s, 2.5, 1.2)
				embers(ctx, ctx.to, 12)
			end)
		end,
	},
}

-- Ember: Kindle. Sparks gather to a flickering flame in the hand; a smouldering cinder is lobbed over, and where it
-- lands the ground scorches and small flames catch at the target's feet.
looks.Kindle = {
	school = "Ember",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			gather(ctx, at, ctx.color, 4, draw)
			local flame = VfxKit.mesh(ctx.root, "Flame", 0.5 * ctx.scale, ctx.color, CFrame.new(at))
			flame.Transparency = 0.15
			local base = flame.Size
			VfxKit.animate(ctx.root, draw, function(alpha)
				local flick = if ctx.reduce then 1 else 0.8 + 0.25 * math.sin(alpha * 40) + 0.15 * math.sin(alpha * 23)
				flame.Size = base * flick * (0.6 + 0.4 * alpha)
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
			-- A crust of char over the glowing cinder, breathing as it smoulders.
			local crust =
				VfxKit.part(ctx.root, CHAR, Vector3.one * 0.7 * size, CFrame.new(ctx.from), Enum.PartType.Ball)
			crust.Transparency = 0.4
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
			flicker(ctx, LookKit.light(cinder, ctx.color, 6 * size, 1.5), ctx.cue.duration)
			fly(ctx, 2.4 * ctx.stage, function(frame, alpha)
				cinder.CFrame = frame * CFrame.Angles(alpha * 8, 0, 0)
				crust.CFrame = cinder.CFrame
				-- Not on the last frame: that can land after the landing has hidden it (seen in Studio: a red ball hung
				-- over the target).
				if alpha < 1 then
					crust.Transparency = if ctx.reduce then 0.4 else 0.3 + 0.35 * math.sin(alpha * math.pi * 6) ^ 2
				end
			end)
			task.delay(ctx.cue.duration, function()
				smoke.Enabled, fire.Enabled = false, false
				retire({ cinder, crust }, 0.9)
				-- It catches: a pop of sparks, scorched ground, and small flames that keep licking at the target's feet.
				local s = ctx.scale
				VfxKit.flash(ctx.root, ctx.to, ctx.glow, 1.4 * s, 0.25, ctx.reduce)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 0.5, 3.5 * s, 0.4)
				scorch(ctx, 1.3 * s, 1.5)
				lick(ctx, ctx.ground, 4, 0.55 * s, 0.8 * s, 1.3)
				afterglow(ctx, ctx.ground + UP * 1.2 * s, ctx.color, 8 * s, 2, 1.4)
				burst(ctx, CFrame.new(ctx.to), ctx.glow, {
					count = ctx.count(12),
					speed = NumberRange.new(4, 9),
					size = 0.25,
					life = 0.5,
					drag = 4,
					accel = -UP * 10,
					fade = ctx.color,
				})
				embers(ctx, ctx.ground + UP * 0.5 * s, 6)
				VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.7)
			end)
		end,
	},
}

-- Ember: Inferno Wyrm. A ring of fire erupts round the caster and whooshes up to burn a gate open in the sky; a great
-- finned wyrm pours out of it onto each enemy in turn, and each strike throws up a pillar of fire that leaves the
-- ground burning.
local function divePath(ctx: Context): (number) -> Vector3
	local away = Vector3.new(ctx.from.X - ctx.to.X, 0, ctx.from.Z - ctx.to.Z)
	away = if away.Magnitude > 1e-3 then away.Unit else Vector3.zAxis
	local side = away:Cross(UP)
	-- The gate hangs low enough to stay on screen from the battle camera (seen in Studio: higher, it was off the top).
	local start = ctx.to + UP * 10 * ctx.stage + away * 3 * ctx.stage + side * 4 * ctx.stage
	local bend = ctx.to + UP * 6 * ctx.stage - side * 2 * ctx.stage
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
				-- The sky burns open where the wyrm will come from (over the first enemy it strikes).
				local gate = divePath(ctx)(0)
				VfxKit.ring(ctx.root, facing(ctx, gate), ctx.color, 0.5 * s, 3 * s, 0.8)
				VfxKit.flash(ctx.root, gate, ctx.glow, 1.6 * s, 0.5, ctx.reduce)
				burst(ctx, CFrame.new(gate), ctx.color, {
					count = ctx.count(24),
					speed = NumberRange.new(1, 2.5),
					size = 1.1,
					life = 1,
					texture = T.Fire,
					drag = 1,
					spin = 60,
					fade = CHAR,
				})
				haze(burst(ctx, CFrame.new(gate), HAZE, {
					count = ctx.count(5),
					speed = NumberRange.new(0.5, 1.5),
					size = 2,
					life = 1.4,
					texture = T.Smoke,
					glow = 0,
					drag = 1,
				}))
			end)
		end,
		Strike = function(ctx)
			local size = ctx.scale
			local path = divePath(ctx)
			local gate = path(0)
			local wyrm = creature(ctx, 16, 0.9 * size, gate)
			local head = wyrm.body[1]
			VfxKit.trail(head, ctx.glow, 0.8 * size, 0.25, ctx.color)
			hotTrail(ctx, head, 0.3 * size, 0.15)
			local fire = stream(ctx, head, ctx.color, 70, {
				count = 0,
				speed = NumberRange.new(0.5, 2),
				size = 0.7,
				life = 0.4,
				texture = T.Fire,
				fade = CHAR,
			})
			flicker(ctx, LookKit.light(head, ctx.glow, 14 * size, 2.5), ctx.cue.duration)
			-- It pours out of a burning gate in the sky.
			VfxKit.ring(ctx.root, facing(ctx, gate), ctx.glow, 0.6 * size, 2.6 * size, 0.45)
			burst(ctx, CFrame.new(gate) * CFrame.Angles(math.pi, 0, 0), ctx.color, {
				count = ctx.count(14),
				speed = NumberRange.new(3, 7),
				size = 0.7,
				life = 0.5,
				texture = T.Fire,
				spread = 40,
				drag = 2,
				fade = CHAR,
			})
			local gap = 0.035
			local tail = gap * (#wyrm.body - 1)
			-- The head lands as the beat ends; the body follows it down into the eruption.
			VfxKit.animate(ctx.root, ctx.cue.duration * (1 + tail), function(alpha)
				slither(wyrm, path, alpha * (1 + tail), gap, -UP, ctx.reduce)
			end)
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
			end)
			task.delay(ctx.cue.duration * (1 + tail), function()
				retire(piecesOf(wyrm), 0.5)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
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
				retire({ flame }, 0.6 + k * 0.08, false)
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
			-- Rings of fire race up the pillar.
			climb(ctx, floor + UP * 0.5 * s, ctx.glow, 1.3 * s, 4 * s, 0.5)
			task.delay(0.1, function()
				climb(ctx, floor + UP * 0.5 * s, ctx.color, 1.5 * s, 3.4 * s, 0.55)
			end)
			crown(ctx, floor + UP * 0.6 * s, 8, 0.7 * s, 2.6 * s, 0.55, 2.6)
			blaze(ctx, ctx.to, s, 30)
			VfxKit.ring(ctx.root, facing(ctx, ctx.to), ctx.glow:Lerp(WHITE, 0.5), 0.5 * s, 3.2 * s, 0.25)
			VfxKit.ring(ctx.root, CFrame.new(floor), ctx.color, 1, 8 * s, 0.5)
			task.delay(0.08, function()
				VfxKit.ring(ctx.root, CFrame.new(floor), ctx.glow, 1, 5 * s, 0.4)
			end)
			scorch(ctx, 2.6 * s, 1.8)
			-- The burn takes hold: flames keep licking round the target, and smoke climbs from the strike.
			task.delay(0.3, function()
				lick(ctx, ctx.ground, 5, 0.42 * s, 0.9 * s, 1.2)
			end)
			local chimney = VfxKit.part(ctx.root, SMOKE, Vector3.one * 0.2, CFrame.new(floor + UP * 2 * s))
			chimney.Transparency = 1
			local smoke = haze(stream(ctx, chimney, HAZE, 16, {
				count = 0,
				speed = NumberRange.new(2, 4),
				size = 2,
				life = 1.3,
				texture = T.Smoke,
				glow = 0,
				spread = 14,
				accel = UP * 2,
			}))
			task.delay(0.6, function()
				smoke.Enabled = false
			end)
			afterglow(ctx, ctx.to, ctx.glow, 14 * s, 3.5, 1.5)
			embers(ctx, ctx.to, 14)
			VfxKit.shake(0.25 * ctx.power, 0.35, ctx.reduce)
		end,
	},
}

-- Ember: Stoke. Sparks gather and the hand's flame is fanned three times; two flames spiral round each other to the
-- ally, and the ally's own fire is fanned up round them.
looks.Stoke = {
	school = "Ember",
	life = 2,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			gather(ctx, at, ctx.glow, 5, draw)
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
			hotTrail(ctx, spark, 0.2 * size, 0.15)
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
			flicker(ctx, LookKit.light(spark, ctx.glow, 7 * size, 1.5), ctx.cue.duration)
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
				retire({ spark, twins[1], twins[2] }, 0.4)
				VfxKit.flash(ctx.root, ctx.to, ctx.glow, 1.5 * size, 0.3, ctx.reduce)
				burst(ctx, CFrame.new(ctx.to), ctx.glow:Lerp(WHITE, 0.3), {
					count = ctx.count(12),
					speed = NumberRange.new(3, 6),
					size = 0.22,
					life = 0.5,
					drag = 3,
					fade = ctx.color,
				})
				-- The ally's fire is fanned up: flames whoosh up round them in a rush of fire, and rings race up their
				-- body (seen in Studio: faster and smaller, it barely read on a player's dais).
				local reach = math.min(1.1 * size, DAIS_TOP - 0.5)
				for i = 1, 4 do
					local angle = i * math.pi / 2 + 0.4
					local foot = ctx.ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach
					local flame = VfxKit.mesh(
						ctx.root,
						"Flame",
						0.55 * size,
						if i % 2 == 0 then GOLD else ctx.glow,
						CFrame.new(foot + UP * 0.5 * size)
					)
					flame.Transparency = 0.05
					VfxKit.tween(flame, 0.65, {
						Size = VfxKit.MeshSizes.Flame * Vector3.new(0.6, 2.4, 0.6) * 0.55 * size,
						CFrame = CFrame.new(foot + UP * 3 * size),
						Transparency = 1,
					}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
				burst(ctx, CFrame.new(ctx.ground + UP * 0.3), ctx.glow, {
					count = ctx.count(26),
					speed = NumberRange.new(5, 9),
					size = 0.7,
					life = 0.6,
					texture = T.Fire,
					spread = 18,
					drag = 1.5,
					fade = CHAR,
				})
				climb(ctx, ctx.ground + UP * 0.2, GOLD, 1.3 * size, 3.2 * size, 0.6)
				task.delay(0.1, function()
					climb(ctx, ctx.ground + UP * 0.2, ctx.glow, 1.1 * size, 2.8 * size, 0.6)
				end)
			end)
		end,
	},
}

-- Ember: Hearthfire. A little hearth glows at the caster's feet as gold motes gather; a lantern of hearth-flame
-- drifts over, and a ring of hearth flames rises round the ally on a pool of warm light.
looks.Hearthfire = {
	school = "Ember",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local s = ctx.scale
			gather(ctx, at, GOLD:Lerp(WHITE, 0.3), 6, draw)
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
			-- A lantern: a flame burning round a bright ember inside a shell of warm light.
			local core = VfxKit.part(
				ctx.root,
				warm:Lerp(WHITE, 0.5),
				Vector3.one * 0.3 * size,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			local kindling = VfxKit.mesh(ctx.root, "Flame", 0.45 * size, ctx.glow, CFrame.new(ctx.from))
			kindling.Transparency = 0.1
			local base = kindling.Size
			local shell =
				VfxKit.part(ctx.root, warm, Vector3.one * 1.1 * size, CFrame.new(ctx.from), Enum.PartType.Ball)
			shell.Transparency = 0.65
			VfxKit.trail(core, warm, 0.6 * size, 0.4, ctx.color)
			local motes = stream(ctx, core, GOLD:Lerp(WHITE, 0.3), 40, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 0.2,
				life = 0.6,
				accel = UP * 2,
			})
			flicker(ctx, LookKit.light(core, warm, 8 * size, 1.5), ctx.cue.duration)
			local seed = math.random() * 100
			fly(ctx, 2, function(frame, alpha)
				core.CFrame = frame
				shell.CFrame = frame
				local f = if ctx.reduce then 1 else 0.8 + 0.4 * math.noise(seed, alpha * 8)
				kindling.Size = base * f
				kindling.CFrame = CFrame.new(frame.Position + UP * 0.1 * size)
			end)
			task.delay(ctx.cue.duration, function()
				motes.Enabled = false
				retire({ core, kindling, shell }, 0.7)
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
			-- A pool of hearth-light spreads under the ally and its warmth lingers.
			pool(ctx, ctx.ground, 2.2 * s, 1.6, { GOLD:Lerp(WHITE, 0.2), ctx.glow, ctx.color }, 0.45)
			afterglow(ctx, ctx.to, GOLD, 10 * s, 2.5, 1.6)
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
			embers(ctx, ctx.to, 8)
		end,
	},
}

-- Ember: Wildfire Mark. A ring of fire closes in front of the hand; a burning dart flies true and brands the target:
-- four flames close in and hold there, flickering (the mark's own diamond and brackets follow), over scorched ground.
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
			hotTrail(ctx, dart, 0.18 * size, 0.12)
			local fire = stream(ctx, dart, ctx.color, 50, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 0.45,
				life = 0.3,
				texture = T.Fire,
				fade = CHAR,
			})
			flicker(ctx, LookKit.light(dart, ctx.glow, 7 * size, 1.5), ctx.cue.duration)
			fly(ctx, 0.2, function(frame, alpha)
				dart.CFrame = frame * CFrame.Angles(0, 0, if ctx.reduce then 0 else alpha * 14)
			end, "accelerate")
			task.delay(ctx.cue.duration, function()
				fire.Enabled = false
				retire({ dart }, 0.4)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 1.5)
			-- The brand faces the camera so it reads from any seat, and it is sized by power alone: the mark is the
			-- spell (seen in Studio: at the dart's small scale the brand was a speck).
			local b = ctx.scale * 1.3
			local face = facing(ctx, ctx.to)
			VfxKit.ring(ctx.root, face, ctx.glow, 0.4 * b, 2.6 * b, 0.35)
			task.delay(0.05, function()
				VfxKit.ring(ctx.root, face, ctx.color, 0.3 * b, 1.8 * b, 0.4)
			end)
			-- Each flame points in to the middle, broad side to the camera (seen in Studio: edge-on they were slivers).
			local inward = CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(0, math.rad(90), 0)
			local brands: { BasePart } = {}
			for i = 1, 4 do
				local spoke = face * CFrame.Angles(0, i * math.pi / 2 + math.pi / 4, 0)
				local flame =
					VfxKit.mesh(ctx.root, "Flame", 0.6 * b, ctx.glow, spoke * CFrame.new(2.2 * b, 0, 0) * inward)
				VfxKit.tween(flame, 0.18, {
					CFrame = spoke * CFrame.new(1 * b, 0, 0) * inward,
					Size = VfxKit.MeshSizes.Flame * 0.5 * b,
				}, Enum.EasingStyle.Quart)
				brands[i] = flame
			end
			task.delay(0.18, function()
				local seed = math.random() * 100
				VfxKit.animate(ctx.root, 0.5, function(alpha)
					for i, flame in brands do
						local f = if ctx.reduce then 1 else 0.8 + 0.4 * math.noise(seed + i, alpha * 5)
						flame.Size = VfxKit.MeshSizes.Flame * 0.5 * b * f
						flame.Transparency = math.clamp((alpha - 0.5) / 0.5, 0, 1)
					end
				end)
			end)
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
			scorch(ctx, 1.4 * s, 1.4)
			afterglow(ctx, ctx.to, ctx.glow, 8 * s, 2, 1)
			embers(ctx, ctx.to, 6)
			VfxKit.shake(0.12 * ctx.power, 0.25, ctx.reduce)
		end,
	},
}

-- Ember: Kindled Heart. Gold motes gather into a heart of fire that kindles in the hand, beating; it floats over to
-- the ally still beating, sinks into their chest and its warmth beats out twice (the regrowth glow then settles in).
local function heartbeat(alpha: number, beats: number): number
	return math.max(0, math.sin(alpha * math.pi * 2 * beats)) ^ 3
end

-- A heart of fire: two lobes and a point, set face-on to the camera by `placeHeart`.
local function heart(ctx: Context, color: Color3, at: Vector3): { BasePart }
	local pieces: { BasePart } = {}
	for k = 1, 3 do
		pieces[k] = VfxKit.part(
			ctx.root,
			color,
			Vector3.one * 0.1,
			CFrame.new(at),
			if k < 3 then Enum.PartType.Ball else Enum.PartType.Block
		)
	end
	return pieces
end

-- Sets the heart at `at`, `width` studs across, facing `eye`.
local function placeHeart(pieces: { BasePart }, at: Vector3, eye: Vector3, width: number)
	local frame = CFrame.lookAt(at, eye)
	local k = width / 1.2
	pieces[1].Size = Vector3.one * 0.62 * k
	pieces[1].CFrame = frame * CFrame.new(-0.28 * k, 0.12 * k, 0)
	pieces[2].Size = Vector3.one * 0.62 * k
	pieces[2].CFrame = frame * CFrame.new(0.28 * k, 0.12 * k, 0)
	pieces[3].Size = Vector3.new(0.62, 0.62, 0.3) * k
	pieces[3].CFrame = frame * CFrame.new(0, -0.18 * k, 0) * CFrame.Angles(0, 0, math.rad(45))
end

looks.KindledHeart = {
	school = "Ember",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local s = ctx.scale
			local eye = eyeOf(ctx)
			gather(ctx, at, GOLD:Lerp(WHITE, 0.3), 6, draw)
			local pieces = heart(ctx, HEART, at)
			local halo = VfxKit.part(ctx.root, ctx.color, Vector3.one * 0.1, CFrame.new(at), Enum.PartType.Ball)
			halo.Transparency = 0.75
			-- The heart kindles in the hand, growing as it beats twice.
			VfxKit.animate(ctx.root, draw, function(alpha)
				local beat = if ctx.reduce then 0 else heartbeat(alpha, 2)
				local width = 0.8 * s * (0.4 + 0.6 * alpha) * (1 + 0.3 * beat)
				placeHeart(pieces, at, eye, width)
				halo.Size = Vector3.one * width * 1.5
			end)
			task.delay(draw, function()
				retire(pieces, 0.1)
				halo.Transparency = 1
				VfxKit.flash(ctx.root, at, GOLD:Lerp(ctx.glow, 0.5), 1.2 * s, 0.3, ctx.reduce)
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
			local eye = eyeOf(ctx)
			local warm = GOLD:Lerp(ctx.glow, 0.5)
			local pieces = heart(ctx, HEART, ctx.from)
			local halo =
				VfxKit.part(ctx.root, ctx.color, Vector3.one * 1.2 * s, CFrame.new(ctx.from), Enum.PartType.Ball)
			halo.Transparency = 0.78
			VfxKit.trail(pieces[3], warm, 0.5 * s, 0.5, ctx.color)
			local light = LookKit.light(pieces[3], warm, 8 * s, 1.5)
			fly(ctx, 2.6 * ctx.stage, function(frame, alpha)
				local beat = if ctx.reduce then 0 else heartbeat(alpha, 2)
				local width = 0.9 * s * (1 + 0.3 * beat)
				placeHeart(pieces, frame.Position, eye, width)
				halo.Size = Vector3.one * width * 1.5
				halo.CFrame = frame
				light.Brightness = 1.5 * (1 + beat)
			end)
			task.delay(ctx.cue.duration, function()
				halo.Transparency = 1
				-- The heart sinks into the ally's chest, and its warmth beats out twice.
				local sink = 0.2
				for _, piece in pieces do
					VfxKit.tween(piece, sink, {
						Size = piece.Size * 0.3,
						CFrame = CFrame.new(ctx.to) * piece.CFrame.Rotation,
						Transparency = 1,
					}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
				retire(pieces, sink + 0.55, false)
				VfxKit.flash(ctx.root, ctx.to, warm, 1.6 * s, 0.4, ctx.reduce)
				for k = 0, 1 do
					task.delay(sink + k * 0.25, function()
						local color = if k == 0 then HEART else GOLD
						VfxKit.ring(ctx.root, CFrame.new(ctx.to), color, 0.5 * s, 2.6 * s, 0.45)
					end)
				end
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), warm, 0.5, 3.5 * s, 0.6)
				burst(ctx, CFrame.new(ctx.to), GOLD:Lerp(WHITE, 0.3), {
					count = ctx.count(14),
					speed = NumberRange.new(2, 4),
					size = 0.25,
					life = 0.9,
					drag = 2,
					fade = ctx.glow,
				})
				afterglow(ctx, ctx.to, warm, 9 * s, 2, 1.2)
			end)
		end,
	},
}

-- Ember: Phoenix Rite. Feathers of flame whirl up round the caster; a phoenix streaming fire from its wingtips and
-- tail beats its wings over the arena and dives into the fallen ally's dais, bursting into feathers that leave its
-- print round the dais as the ashes stir and catch (the rebirth pillar rises after it).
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
			-- Streamers of flame from the wingtips and a long burning tail.
			for _, feathers in wings do
				tipTrail(feathers[1], ctx.glow:Lerp(WHITE, 0.3), 0.4 * s, 0.35, ctx.color)
			end
			VfxKit.trail(tail[3], GOLD, 0.8 * s, 0.5, ctx.color)
			hotTrail(ctx, tail[3], 0.3 * s, 0.4)
			local fire = stream(ctx, body, ctx.color, 60, {
				count = 0,
				speed = NumberRange.new(0.5, 1.5),
				size = 0.6,
				life = 0.4,
				texture = T.Fire,
				fade = CHAR,
			})
			flicker(ctx, LookKit.light(body, ctx.glow, 14 * s, 2.5), ctx.cue.duration)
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
				retire(tail, 0.6)
				retire({ body, head, crest }, 0.6)
				-- It bursts into feathers as it lands.
				LookKit.scatter(finish, feathers, 4 * s, 0.7)
				retire(feathers, 0.75, false)
				VfxKit.flash(ctx.root, finish, ctx.glow:Lerp(WHITE, 0.3), 2.4 * s, 0.4, ctx.reduce)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.glow, 1, 6 * s, 0.5)
				VfxKit.sound(ctx.root, "SfxEmberBlast", finish, 1.2)
				-- Its print: eight feathers fan out round the dais, rising as they fade.
				for i = 1, 8 do
					local turn = CFrame.new(ctx.ground + UP * 0.15) * CFrame.Angles(0, i * math.pi / 4, 0)
					local lift = CFrame.Angles(math.rad(20), 0, 0)
					local feather = VfxKit.mesh(
						ctx.root,
						"Petal",
						0.9 * s,
						if i % 2 == 0 then GOLD else ctx.glow,
						turn * CFrame.new(0, 0, -0.6 * s) * lift
					)
					VfxKit.tween(feather, 0.7, {
						CFrame = turn * CFrame.new(0, 0.6 * s, -1.6 * s) * lift,
						Transparency = 1,
					}, Enum.EasingStyle.Quart)
				end
				-- The ashes stir and catch fire as they rise.
				burst(ctx, CFrame.new(ctx.ground + UP * 0.3), ASH, {
					count = ctx.count(24),
					speed = NumberRange.new(1.5, 4),
					size = 0.3,
					life = 1.4,
					accel = UP * 3,
					spread = 60,
					drag = 1,
					spin = 120,
					glow = 0.3,
					fade = ctx.glow,
				})
				afterglow(ctx, finish, ctx.glow, 12 * s, 3, 1.4)
				embers(ctx, finish, 12)
			end)
		end,
	},
}

-- Ember: Purifying Flame. Pale motes gather to a pale flame in the hand; a wave of white fire washes across the whole
-- team, and as it reaches each ally a pale flame rises through them and what clung to them burns off as dark wisps
-- that turn to light (the cleanse and the boost land after it).
looks.PurifyingFlame = {
	school = "Ember",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at = hand(ctx)
			local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
			local pale = ctx.glow:Lerp(WHITE, 0.6)
			gather(ctx, at, pale, 6, draw)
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
			local allies: { { spot: Vector3, body: Vector3 } } = {}
			local farthest = 1
			for _, id in LookKit.teamOf(ctx) do
				local spot = ArenaView.groundPoint(ctx.view, id)
				if spot then
					local body = ArenaView.aimPoint(ctx.view, id) or spot + UP * 2.5
					table.insert(allies, { spot = spot, body = body })
					farthest = math.max(farthest, (spot - start).Magnitude)
				end
			end
			-- The wave sweeps out from the caster, a gold one hard behind it, and lights each ally as it reaches them.
			VfxKit.ring(ctx.root, CFrame.new(start + UP * 0.25), pale, s, farthest + 2 * s, ctx.cue.duration + 0.2)
			task.delay(0.12, function()
				VfxKit.ring(
					ctx.root,
					CFrame.new(start + UP * 0.2),
					GOLD:Lerp(WHITE, 0.4),
					s,
					farthest + s,
					ctx.cue.duration
				)
			end)
			for _, ally in allies do
				local spot = ally.spot
				local wait = ctx.cue.duration * 0.8 * (spot - start).Magnitude / farthest
				task.delay(wait, function()
					VfxKit.ring(ctx.root, CFrame.new(spot + UP * 0.2), GOLD:Lerp(WHITE, 0.5), 0.5, 3 * s, 0.5)
					crown(ctx, spot + UP * 0.3 * s, 6, 0.45 * s, 1.1 * s, 0.6, 2.4, { pale, GOLD:Lerp(WHITE, 0.4) })
					VfxKit.flash(ctx.root, spot + UP * 2 * s, pale, 1.3 * s, 0.4, ctx.reduce)
					local column = VfxKit.mesh(ctx.root, "Flame", 0.5 * s, pale, CFrame.new(spot + UP * 0.6 * s))
					VfxKit.tween(column, 0.6, {
						Size = VfxKit.MeshSizes.Flame * Vector3.new(0.7, 2.6, 0.7) * 0.5 * s,
						CFrame = CFrame.new(spot + UP * 3 * s),
						Transparency = 1,
					}, Enum.EasingStyle.Quart)
					burst(ctx, CFrame.new(spot), pale, {
						count = ctx.count(10),
						speed = NumberRange.new(2, 4),
						size = 0.25,
						life = 0.9,
						accel = UP * 4,
						spread = 25,
					})
					burst(ctx, CFrame.new(ally.body), GRIME, {
						count = ctx.count(8),
						speed = NumberRange.new(1, 2.5),
						size = 1,
						life = 1.1,
						texture = T.Smoke,
						glow = 0,
						accel = UP * 3,
						spread = 50,
						fade = pale,
					})
				end)
			end
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 1.2)
		end,
	},
}

return looks
