--!strict
-- A batch 6: the status framework. Owner: A. Draws every lasting status on its fighter (StatusArt says where, how
-- important and in which school's skin) and plays its life: it forms in when the status lands, holds quietly, flares
-- when it ticks or takes a hit, and ends Used (spent doing its job), Broken (dispelled, cleansed, shattered) or
-- Expired (ran out). Spells stay the spectacle; these stay subtle and readable from the battle camera.
--
-- One frame loop moves every aura. A shape only places its pieces (`step`); the loop then applies what every aura
-- shares: growing in, flaring, going quiet when the fighter is crowded, and the budget. Auras keep their own part
-- budget (MaxParts), so long fights never starve the spell looks of theirs (VfxKit.MaxParts).
--
-- Driven from outside: `sync` every frame with the snapshot as the screen shows it (BattleState.shownSnapshot),
-- `note` when a round starts playing (who placed what, how things ended), `pulse` / `land` / `resist` from the
-- round's cues (SpellEffects).

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ArenaView = require("./ArenaView")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local StatusArt = require("@game/ReplicatedStorage/Shared/Art/StatusArt")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local VfxKit = require("./VfxKit")

type BattleSnapshot = CombatTypes.BattleSnapshot

local StatusFx = {}

StatusFx.MaxParts = 160 -- performance budget for every aura in the battle; an aura past it shows only on the HUD
StatusFx.FormSeconds = 0.45

local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)
local GREY = Color3.fromRGB(120, 124, 136)
local RING_UNIT = VfxKit.MeshSizes.Ring.X / 2 -- a ring mesh's radius at scale 1

-- A piece of an aura. `step` sets its CFrame and may set `scale` and `fade`; the loop sets Size and Transparency.
type Piece = {
	part: BasePart,
	size: Vector3, -- at rest
	clear: number, -- transparency at rest
	scale: number,
	fade: number, -- 0 shown .. 1 gone, from the shape
}
type Glow = { emitter: ParticleEmitter, rate: number }
type Lamp = { light: PointLight, brightness: number, mul: number }

type Skin = {
	color: Color3,
	glow: Color3,
	accent: Color3,
	dull: Color3,
	material: Enum.Material,
	mote: string,
	piece: string,
	motion: string,
	school: string,
}

export type Aura = {
	key: string,
	id: string,
	kind: string,
	info: StatusArt.Info,
	skin: Skin,
	model: Model,
	pieces: { Piece },
	glows: { Glow },
	lamps: { Lamp },
	trails: { Trail },
	cost: number,
	amount: number,
	turns: number,
	stacks: number,
	born: number,
	grow: number, -- 0 .. 1 while forming in
	boost: number, -- 1 on a flare, fading back to 0
	quiet: number, -- 0 loud .. 1 hidden (crowding)
	quietTarget: number,
	calm: number, -- particle rates scale by this on a crowded fighter
	slot: number, -- Crown: its place in the row over the head
	slots: number,
	state: "live" | "ending" | "failed",
	ground: Vector3,
	height: number,
	u: number, -- sizes are authored for a player (aim height 3); enemies are bigger
	radius: number, -- round the body
	facing: Vector3, -- where the fighter faces (flat)
	center: Vector3, -- where its flares and endings burst (shapes keep it current)
	phase: number,
	data: { [string]: any },
	shape: Shape,
}

type Shape = {
	cost: number,
	build: (a: Aura) -> (),
	step: (a: Aura, t: number, dt: number) -> (),
	update: ((a: Aura, amount: number, stacks: number) -> ())?,
	pulse: ((a: Aura) -> ())?,
	finish: { [string]: (a: Aura) -> number }?, -- by ending; returns seconds until the model goes
}

type Fx = {
	battleId: string?,
	folder: Instance?,
	auras: { [string]: Aura },
	sources: { [string]: string },
	endings: { [string]: string },
	ended: { [string]: number }, -- when each aura last ended (a tick landing as it ends still counts as shown)
	passing: { [Aura]: boolean }, -- shown briefly for a status that didn't take
	parts: number,
	reduce: boolean,
}

local shapes: { [string]: Shape } = {}
local states: { [any]: Fx } = setmetatable({}, { __mode = "k" }) :: any
local loop: RBXScriptConnection? = nil
local camRight, eye = Vector3.xAxis, Vector3.new(0, 20, 0)

local function color(name: string, fallback: Color3): Color3
	local ok, value = pcall(Palette.color, name)
	return if ok then value else fallback
end

local function skinOf(school: string): Skin
	local s = StatusArt.skinOf(school)
	local main = color(s.color, GREY)
	local material = (Enum.Material :: any)[s.material] or Enum.Material.Neon
	return {
		color = main,
		glow = color(s.glow, main),
		accent = color(s.accent, WHITE),
		dull = main:Lerp(GREY, 0.55),
		material = material,
		mote = (VfxKit.Textures :: any)[s.mote] or VfxKit.Textures.Spark,
		piece = s.piece,
		motion = s.motion,
		school = school,
	}
end

local function keyOf(id: string, kind: string): string
	return `{id}:{kind}`
end

local function flat(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else fallback
end

-- Pieces ---------------------------------------------------------------------------------------------------------

local function own(a: Aura, part: BasePart, clear: number): Piece
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = a.model
	local piece = { part = part, size = part.Size, clear = clear, scale = 1, fade = 0 }
	table.insert(a.pieces, piece)
	return piece
end

-- A block or ball glowing in `tint` (`material` for solid pieces).
local function block(
	a: Aura,
	tint: Color3,
	size: Vector3,
	clear: number,
	shape: Enum.PartType?,
	material: Enum.Material?
): Piece
	local part = Instance.new("Part")
	part.Shape = shape or Enum.PartType.Block
	part.Material = material or Enum.Material.Neon
	part.Color = tint
	part.Size = size
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return own(a, part, clear)
end

-- One of the shared meshes (VfxKit.MeshSizes) at `scale`.
local function mesh(a: Aura, name: string, scale: number, tint: Color3, clear: number, material: Enum.Material?): Piece
	local size = ((VfxKit.MeshSizes :: any)[name] or Vector3.one) * scale
	local template = ArenaView.findAsset("VfxMesh" .. name)
	local part: BasePart
	if template and template:IsA("MeshPart") then
		part = template:Clone()
	else
		part = Instance.new("Part")
		local special = Instance.new("SpecialMesh")
		special.MeshType = Enum.MeshType.Sphere
		special.Parent = part
	end
	part.Material = material or Enum.Material.Neon
	part.Color = tint
	part.Size = size
	return own(a, part, clear)
end

-- A flat ring (a ring mesh) `radius` studs round.
local function ring(a: Aura, radius: number, tint: Color3, clear: number): Piece
	return mesh(a, "Ring", radius / RING_UNIT, tint, clear)
end

-- An unseen holder for particles or a trail (not a counted piece of the look).
local function holder(a: Aura, size: Vector3): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.Parent = a.model
	return part
end

type MoteOptions = {
	rate: number,
	size: number,
	speed: NumberRange,
	life: number,
	accel: Vector3?,
	spread: number?,
	glow: number?,
	texture: string?,
	tint: Color3?,
	drag: number?,
}

-- Motes streaming from `on` (from its whole volume: a body-sized holder fills the space round the fighter).
local function motes(a: Aura, on: BasePart, o: MoteOptions): ParticleEmitter
	local emitter = VfxKit.particles(on :: any, o.tint or a.skin.glow, {
		count = 0,
		speed = o.speed,
		size = o.size,
		life = o.life,
		texture = o.texture or a.skin.mote,
		spread = o.spread,
		accel = o.accel,
		glow = o.glow,
		drag = o.drag,
	})
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Rate = 0
	emitter.Enabled = true
	table.insert(a.glows, { emitter = emitter, rate = o.rate })
	return emitter
end

local function lamp(a: Aura, on: BasePart, tint: Color3, range: number, brightness: number): Lamp
	local light = Instance.new("PointLight")
	light.Color = tint
	light.Range = range
	light.Brightness = 0
	light.Shadows = false
	light.Parent = on
	local l = { light = light, brightness = brightness, mul = 1 }
	table.insert(a.lamps, l)
	return l
end

local function trail(a: Aura, on: BasePart, tint: Color3, width: number, life: number): Trail
	local t = VfxKit.trail(on, tint, width, life, a.skin.color)
	table.insert(a.trails, t)
	return t
end

-- A one-off burst of motes at `at`, cleaned up on its own.
local function puff(parent: Instance, at: Vector3, tint: Color3, count: number, o: MoteOptions)
	local model = Instance.new("Model")
	model.Name = "StatusPuff"
	model.Parent = parent
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.CFrame = CFrame.new(at)
	part.Parent = model
	local emitter = VfxKit.particles(part :: any, tint, {
		count = count,
		speed = o.speed,
		size = o.size,
		life = o.life,
		texture = o.texture,
		spread = o.spread,
		accel = o.accel,
		glow = o.glow,
		drag = o.drag,
	})
	emitter:Emit(count)
	Debris:AddItem(model, o.life + 0.5)
end

-- Places -----------------------------------------------------------------------------------------------------------

local function chest(a: Aura): Vector3
	return a.ground + UP * a.height * 0.95
end

-- Over the head, in its slot of the row (the row faces the camera).
local function crown(a: Aura): Vector3
	local spread = 1.25 * a.u
	local offset = (a.slot - (a.slots + 1) / 2) * spread
	return a.ground + UP * (a.height * 2.05 + 0.35 * a.u) + camRight * offset
end

-- A frame at `at` whose up faces the camera (a ring on it is a full circle on screen).
local function toCamera(at: Vector3): CFrame
	return CFrame.lookAt(at, eye) * CFrame.Angles(math.rad(90), 0, 0)
end

-- A frame whose look (a mesh's tip: shards, petals, slashes) points along `dir`, its up roughly `up`.
local function pointing(at: Vector3, dir: Vector3, up: Vector3?): CFrame
	local d = if dir.Magnitude > 1e-4 then dir.Unit else UP
	local u = up or UP
	if math.abs(d:Dot(u.Unit)) > 0.98 then
		u = camRight
	end
	return CFrame.lookAt(at, at + d, u)
end

-- Where a mesh rises from `base` along `dir`: its middle, so its root sits on `base`.
local function rooted(piece: Piece, base: Vector3, dir: Vector3, length: number): CFrame
	return pointing(base + dir.Unit * length * piece.scale * 0.5, dir)
end

-- How far a shard/petal/flame mesh reaches along its tip at its built size.
local function reach(piece: Piece, name: string): number
	return if name == "Flame" then piece.size.Y else piece.size.Z
end

-- A mesh whose tip runs along `dir`: Flame rises along +Y, the others point along -Z.
local function along(name: string, center: Vector3, dir: Vector3): CFrame
	if name == "Flame" then
		local d = dir.Unit
		local side = if math.abs(d.Y) > 0.98 then camRight else d:Cross(UP).Unit
		return CFrame.fromMatrix(center, side, d)
	end
	return pointing(center, dir)
end

local function wobble(a: Aura, t: number, speed: number): number
	return math.sin(t * speed + a.phase)
end

-- Endings ----------------------------------------------------------------------------------------------------------

local function stopGlows(a: Aura)
	for _, g in a.glows do
		g.emitter.Enabled = false
	end
	for _, l in a.lamps do
		VfxKit.tween(l.light, 0.3, { Brightness = 0 })
	end
	for _, tr in a.trails do
		tr.Enabled = false
	end
end

local function tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	TweenService:Create(
		instance,
		TweenInfo.new(math.max(seconds, 0.01), style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		goal
	):Play()
end

local function shown(piece: Piece): boolean
	return piece.part.Transparency < 0.99
end

-- Ran out: it fades and shrinks where it is.
local function expire(a: Aura): number
	for _, piece in a.pieces do
		if shown(piece) then
			tween(piece.part, 0.6, { Transparency = 1, Size = piece.part.Size * 0.35 })
		end
	end
	return 0.7
end

-- Used: it flares and is spent, rising and fading.
local function used(a: Aura): number
	for _, piece in a.pieces do
		if shown(piece) then
			local part = piece.part
			tween(part, 0.12, { Size = part.Size * 1.35, Transparency = math.max(0, part.Transparency * 0.4) })
			task.delay(0.12, function()
				if part.Parent then
					local out = flat(part.Position - a.center, a.facing)
					tween(part, 0.45, {
						CFrame = part.CFrame + UP * 0.9 * a.u + out * 0.5 * a.u,
						Transparency = 1,
						Size = part.Size * 0.4,
					})
				end
			end)
		end
	end
	puff(a.model.Parent or a.model, a.center, a.skin.glow, 10, {
		rate = 0,
		size = 0.35 * a.u,
		speed = NumberRange.new(2 * a.u, 4 * a.u),
		life = 0.6,
		spread = 180,
		drag = 3,
		texture = a.skin.mote,
	})
	return 0.65
end

-- Broken: it shatters outward.
local function broken(a: Aura): number
	local rng = Random.new()
	for _, piece in a.pieces do
		if shown(piece) then
			local part = piece.part
			local out = part.Position - a.center
			out = if out.Magnitude > 0.05 then out.Unit else rng:NextUnitVector()
			local spin = CFrame.Angles(rng:NextNumber(-2, 2), rng:NextNumber(-2, 2), rng:NextNumber(-2, 2))
			tween(part, 0.5, {
				CFrame = (part.CFrame + out * 2.2 * a.u + UP * 0.4 * a.u) * spin,
				Transparency = 1,
			}, Enum.EasingStyle.Quart)
		end
	end
	puff(a.model.Parent or a.model, a.center, a.skin.color, 14, {
		rate = 0,
		size = 0.4 * a.u,
		speed = NumberRange.new(3 * a.u, 6 * a.u),
		life = 0.55,
		spread = 180,
		drag = 4,
	})
	return 0.6
end

local ENDINGS: { [string]: (Aura) -> number } = { Expired = expire, Used = used, Broken = broken }

local function finish(fx: Fx, a: Aura, how: string)
	if a.state ~= "live" then
		return
	end
	if a.cost == 0 then
		a.state = "ending"
		a.model:Destroy() -- never built (over the budget): nothing to play
		return
	end
	a.state = "ending"
	stopGlows(a)
	local custom = a.shape.finish and a.shape.finish[how]
	local seconds
	if fx.reduce and how ~= "Expired" then
		seconds = expire(a) -- reduce motion: nothing flies
	elseif custom then
		seconds = custom(a)
	else
		seconds = (ENDINGS[how] or expire)(a)
	end
	local model = a.model
	task.delay(seconds, function()
		model:Destroy()
		fx.parts -= a.cost
	end)
end

-- Shapes -----------------------------------------------------------------------------------------------------------
-- Sizes are in `a.u` (1 for a player, bigger for an enemy) and `a.radius` (round the body).

-- Burn: tongues of fire lick up round their feet, embers rise and a low light flickers.
shapes.Burn = {
	cost = 4,
	build = function(a)
		local name = a.skin.piece
		for i = 1, 3 do
			local tint = a.skin.color:Lerp(a.skin.glow, (i - 1) / 2)
			mesh(a, name, (if name == "Flame" then 0.75 else 1.1) * a.u, tint, 0.2)
		end
		local base = holder(a, Vector3.new(1.6 * a.radius, 0.3, 1.6 * a.radius))
		a.data.base = base
		motes(a, base, {
			rate = 5,
			size = 0.3 * a.u,
			speed = NumberRange.new(1.2 * a.u, 2.6 * a.u),
			life = 0.9,
			accel = UP * 2 * a.u,
			spread = 18,
		})
		a.data.lamp = lamp(a, base, a.skin.glow, 7 * a.u, 0.8)
	end,
	step = function(a, t)
		local name = a.skin.piece
		local more = 0.85 + 0.15 * math.min(a.stacks, 3)
		a.data.base.CFrame = CFrame.new(a.ground + UP * 0.25)
		for i, piece in a.pieces do
			local angle = a.phase + i * 2.094 + t * 0.5
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local flick = 0.75 + 0.18 * math.sin(t * 11 + i * 1.7) + 0.08 * math.sin(t * 23 + i)
			piece.scale = flick * more
			local dir = (UP + out * 0.18).Unit
			local length = reach(piece, name)
			piece.part.CFrame = along(name, a.ground + out * 0.62 * a.radius + dir * length * piece.scale * 0.5, dir)
		end
		a.data.lamp.mul = 0.8 + 0.3 * math.sin(t * 17 + a.phase)
		a.center = a.ground + UP * 0.6 * a.u
	end,
	pulse = function(a)
		a.boost = 1
		puff(a.model, a.ground + UP * 0.3, a.skin.glow, 12, {
			rate = 0,
			size = 0.35 * a.u,
			speed = NumberRange.new(2 * a.u, 4 * a.u),
			life = 0.8,
			spread = 25,
			accel = UP * 3 * a.u,
			texture = a.skin.mote,
		})
	end,
	finish = {
		Broken = function(a)
			-- Quenched: a hiss of steam and the flames are out.
			for _, piece in a.pieces do
				tween(piece.part, 0.2, { Transparency = 1, Size = piece.part.Size * 0.2 })
			end
			puff(a.model.Parent or a.model, a.ground + UP * 0.5, WHITE, 12, {
				rate = 0,
				size = 1.1 * a.u,
				speed = NumberRange.new(1 * a.u, 2.5 * a.u),
				life = 1,
				spread = 40,
				accel = UP * 1.5 * a.u,
				texture = VfxKit.Textures.Smoke,
				glow = 0.2,
				drag = 1,
			})
			return 0.3
		end,
		Expired = function(a)
			puff(a.model.Parent or a.model, a.ground + UP * 0.5, GREY, 6, {
				rate = 0,
				size = 0.8 * a.u,
				speed = NumberRange.new(0.6 * a.u, 1.4 * a.u),
				life = 1,
				spread = 25,
				accel = UP * a.u,
				texture = VfxKit.Textures.Smoke,
				glow = 0,
			})
			return expire(a)
		end,
	},
}

-- Shield: a sheer shell round them over a slowly turning rim, a few pieces of its school drifting round it. It fades
-- as it wears thin, ripples when it takes a hit and shatters when it breaks.
shapes.Shield = {
	cost = 5,
	build = function(a)
		local shell =
			block(a, a.skin.color, Vector3.one * 2.15 * a.radius, 0.45, Enum.PartType.Ball, Enum.Material.ForceField)
		a.data.shell = shell
		a.data.rim = ring(a, 1.1 * a.radius, a.skin.glow, 0.35)
		a.data.facets = {}
		for _ = 1, 3 do
			table.insert(a.data.facets, mesh(a, a.skin.piece, 0.5 * a.u, a.skin.accent, 0.15, a.skin.material))
		end
		a.data.full = math.max(a.amount, 1)
	end,
	step = function(a, t)
		local center = chest(a)
		a.center = center
		local worn = math.clamp(a.amount / a.data.full, 0.35, 1)
		local shell: Piece = a.data.shell
		shell.part.CFrame = CFrame.new(center)
		shell.scale = 1 + 0.015 * wobble(a, t, 2) + 0.06 * a.boost * math.sin(t * 40)
		shell.fade = (1 - worn) * 0.6
		local rim: Piece = a.data.rim
		rim.part.CFrame = CFrame.new(a.ground + UP * 0.12) * CFrame.Angles(0, t * 0.3, 0)
		for i, facet: Piece in a.data.facets do
			local angle = a.phase + i * 2.094 + t * 0.35
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local at = center + out * 1.07 * a.radius + UP * 0.25 * a.u * wobble(a, t + i, 0.8)
			facet.part.CFrame = along(a.skin.piece, at, UP)
		end
	end,
	update = function(a, amount)
		if amount < a.amount then
			a.boost = 1 -- a hit landed on it
		elseif amount > a.amount then
			a.data.full = math.max(a.data.full, amount)
		end
	end,
	finish = {
		Broken = function(a)
			-- The shell pops outward as its pieces fly.
			local shell: Piece = a.data.shell
			tween(shell.part, 0.25, { Size = shell.part.Size * 1.3, Transparency = 1 })
			table.remove(a.pieces, table.find(a.pieces, shell) :: number)
			return broken(a)
		end,
	},
}

-- Freeze: shards of ice lean in round their legs in a cold mist. Losing a turn makes the ice shiver; it thaws into
-- the dais when it runs out and bursts when it is shattered or cleansed.
shapes.Freeze = {
	cost = 5,
	build = function(a)
		for i = 1, 5 do
			local tint = a.skin.color:Lerp(a.skin.accent, 0.25 + 0.1 * (i % 2))
			mesh(a, "Shard", (2.1 + 0.3 * (i % 2)) * a.u, tint, 0.25, a.skin.material)
		end
		local base = holder(a, Vector3.new(1.6 * a.radius, 0.6 * a.height, 1.6 * a.radius))
		a.data.base = base
		motes(a, base, {
			rate = 2.5,
			size = 1.1 * a.u,
			speed = NumberRange.new(0.2 * a.u, 0.6 * a.u),
			life = 2,
			accel = -UP * 0.4 * a.u,
			texture = VfxKit.Textures.Smoke,
			tint = a.skin.accent,
			glow = 0.2,
		})
		a.data.lamp = lamp(a, base, a.skin.glow, 6 * a.u, 0.5)
	end,
	step = function(a, t)
		a.data.base.CFrame = CFrame.new(a.ground + UP * 0.3 * a.height)
		a.center = a.ground + UP * 0.8 * a.u
		local shiver = a.boost
		for i, piece in a.pieces do
			local angle = a.phase + i * 1.2566
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local tip = (UP * math.cos(math.rad(20)) - out * math.sin(math.rad(20))).Unit
			local base = a.ground + out * 0.62 * a.radius
			if shiver > 0 then
				base += Vector3.new(math.sin(t * 61 + i), 0, math.cos(t * 53 + i)) * 0.08 * a.u * shiver
			end
			piece.part.CFrame = rooted(piece, base, tip, piece.size.Z)
			piece.fade = 0.12 * (0.5 + 0.5 * math.sin(t * 1.3 + i))
		end
	end,
	pulse = function(a)
		a.boost = 1
		puff(a.model, a.center, a.skin.accent, 10, {
			rate = 0,
			size = 0.25 * a.u,
			speed = NumberRange.new(2 * a.u, 4 * a.u),
			life = 0.5,
			spread = 70,
			accel = -UP * 6 * a.u,
		})
	end,
	finish = {
		Expired = function(a)
			-- Thaw: the shards sink into the dais as they melt, dripping.
			for _, piece in a.pieces do
				local part = piece.part
				tween(part, 0.9, { CFrame = part.CFrame - UP * part.Size.Z * 0.8, Transparency = 1 })
			end
			puff(a.model.Parent or a.model, a.ground + UP * 0.8 * a.u, a.skin.accent, 8, {
				rate = 0,
				size = 0.15 * a.u,
				speed = NumberRange.new(0.2, 0.8),
				life = 0.8,
				spread = 180,
				accel = -UP * 8 * a.u,
			})
			return 1
		end,
	},
}

-- A crest of three spikes over the head: pointing up for a boost (Charm), down and dull for a hex (Weakness).
local function crest(a: Aura, rising: boolean)
	local tint = if rising then a.skin.glow else a.skin.dull
	for i = 1, 3 do
		local middle = i == 2
		mesh(
			a,
			"Shard",
			(if middle then 1.25 else 0.95) * a.u,
			if middle then tint:Lerp(WHITE, 0.25) else tint,
			if rising then 0.08 else 0.25
		)
	end
	a.data.halo = ring(a, 0.7 * a.u, if rising then a.skin.color else a.skin.dull, 0.6)
	local body = holder(a, Vector3.new(1.6 * a.radius, 1.6 * a.height, 1.6 * a.radius))
	a.data.body = body
	motes(a, body, {
		rate = 2.5,
		size = 0.22 * a.u,
		speed = NumberRange.new(0.4 * a.u, 0.9 * a.u),
		life = 1.4,
		accel = UP * (if rising then 1.2 else -1.2) * a.u,
		tint = if rising then a.skin.glow else a.skin.dull,
	})
end

local function crestStep(a: Aura, t: number, rising: boolean)
	local top = crown(a)
	local bob = (if rising then 0.12 else 0.07) * a.u * wobble(a, t, if rising then 1.6 else 0.9)
	local at = top + UP * bob
	a.center = at
	a.data.body.CFrame = CFrame.new(a.ground + UP * a.height * 0.9)
	local towardCam = (eye - at).Unit
	local fan = { -28, 0, 28 }
	for i, piece in a.pieces do
		if piece == a.data.halo then
			continue
		end
		local angle = math.rad(fan[i] or 0)
		local dir = (UP * math.cos(angle) + camRight * math.sin(angle)) * (if rising then 1 else -1)
		local root = at + dir * 0.15 * a.u
		piece.part.CFrame = pointing(root + dir * piece.size.Z * piece.scale * 0.5, dir, towardCam)
	end
	local halo: Piece = a.data.halo
	halo.part.CFrame = toCamera(at + (if rising then UP * 0.4 * a.u else -UP * 0.3 * a.u))
	halo.scale = 1 + 0.06 * wobble(a, t, 2.4)
end

-- Charm: an empowering crest rises over the head and motes climb round them. Spent by their next damaging spell (it
-- surges up and is gone); dispelled, it cracks and falls.
shapes.Charm = {
	cost = 4,
	build = function(a)
		crest(a, true)
	end,
	step = function(a, t)
		crestStep(a, t, true)
	end,
	finish = {
		Used = function(a)
			for _, piece in a.pieces do
				local part = piece.part
				tween(
					part,
					0.35,
					{ CFrame = part.CFrame + UP * 2 * a.u, Transparency = 1, Size = part.Size * 1.3 },
					Enum.EasingStyle.Quart,
					Enum.EasingDirection.In
				)
			end
			puff(a.model.Parent or a.model, a.center, a.skin.glow, 10, {
				rate = 0,
				size = 0.3 * a.u,
				speed = NumberRange.new(2 * a.u, 5 * a.u),
				life = 0.5,
				spread = 30,
				drag = 3,
			})
			return 0.45
		end,
		Broken = function(a)
			for _, piece in a.pieces do
				local part = piece.part
				tween(
					part,
					0.6,
					{ CFrame = (part.CFrame - UP * 1.6 * a.u) * CFrame.Angles(1.2, 0, 0.8), Transparency = 1 },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
			end
			return 0.65
		end,
	},
}

-- Weakness: a dull crest hangs point-down over the head and motes sink off them. Spent by their next damaging spell
-- (it drips away); cleansed, it lifts off in light.
shapes.Weakness = {
	cost = 4,
	build = function(a)
		crest(a, false)
	end,
	step = function(a, t)
		crestStep(a, t, false)
	end,
	finish = {
		Used = function(a)
			for _, piece in a.pieces do
				local part = piece.part
				tween(
					part,
					0.55,
					{ CFrame = part.CFrame - UP * 1.4 * a.u, Transparency = 1, Size = part.Size * 0.5 },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
			end
			return 0.6
		end,
		Broken = function(a)
			for _, piece in a.pieces do
				local part = piece.part
				part.Color = WHITE
				tween(part, 0.5, { CFrame = part.CFrame + UP * 1.2 * a.u, Transparency = 1 })
			end
			puff(a.model.Parent or a.model, a.center, WHITE, 10, {
				rate = 0,
				size = 0.25 * a.u,
				speed = NumberRange.new(1 * a.u, 2.5 * a.u),
				life = 0.8,
				spread = 50,
				accel = UP * 2 * a.u,
			})
			return 0.55
		end,
	},
}

-- Mark: a turning reticle over the head with four brackets aiming in. When it goes off the brackets snap shut.
shapes.Mark = {
	cost = 5,
	build = function(a)
		a.data.reticle = ring(a, 0.62 * a.u, a.skin.glow, 0.15)
		a.data.brackets = {}
		for _ = 1, 4 do
			table.insert(
				a.data.brackets,
				block(a, a.skin.color:Lerp(WHITE, 0.2), Vector3.new(0.13, 0.13, 0.45) * a.u, 0.05)
			)
		end
	end,
	step = function(a, t)
		local at = crown(a)
		a.center = at
		local reticle: Piece = a.data.reticle
		reticle.part.CFrame = toCamera(at) * CFrame.Angles(0, t * 1.2, 0)
		local camLook = (eye - at).Unit -- toward the camera
		local right = camRight
		local up = camLook:Cross(right).Unit
		local close = a.data.closing or 0
		for k, piece: Piece in a.data.brackets do
			local angle = math.rad(45 + 90 * k) - t * 0.8
			local radial = right * math.cos(angle) + up * math.sin(angle)
			local d = (0.98 + 0.08 * math.sin(t * 3 + k)) * a.u * (1 - 0.8 * close)
			local pos = at + radial * d
			piece.part.CFrame = CFrame.lookAt(pos, at, camLook)
		end
	end,
	finish = {
		Used = function(a)
			-- It goes off: the brackets snap onto the target and the reticle pinches shut in a flash.
			for _, piece: Piece in a.data.brackets do
				tween(
					piece.part,
					0.15,
					{ CFrame = CFrame.new(a.center) * piece.part.CFrame.Rotation },
					Enum.EasingStyle.Quart,
					Enum.EasingDirection.In
				)
			end
			local reticle: Piece = a.data.reticle
			tween(
				reticle.part,
				0.15,
				{ Size = reticle.part.Size * 0.2 },
				Enum.EasingStyle.Quart,
				Enum.EasingDirection.In
			)
			task.delay(0.15, function()
				for _, piece in a.pieces do
					tween(piece.part, 0.2, { Transparency = 1 })
				end
				puff(a.model.Parent or a.model, a.center, a.skin.glow, 12, {
					rate = 0,
					size = 0.35 * a.u,
					speed = NumberRange.new(3 * a.u, 6 * a.u),
					life = 0.45,
					spread = 180,
					drag = 4,
				})
			end)
			return 0.45
		end,
	},
}

-- Taunt: a crown of spikes turns over the head, and a call rings out from their dais now and then.
shapes.Taunt = {
	cost = 6,
	build = function(a)
		for i = 1, 5 do
			local tint = a.skin.color:Lerp(a.skin.accent, 0.3 + 0.1 * (i % 2))
			mesh(a, "Shard", 0.85 * a.u, tint, 0.12, a.skin.material)
		end
		a.data.call = ring(a, a.radius, a.skin.glow, 0.55)
	end,
	step = function(a, t)
		local at = crown(a) - UP * 0.25 * a.u
		a.center = at
		local i = 0
		for _, piece in a.pieces do
			if piece == a.data.call then
				continue
			end
			i += 1
			local angle = a.phase + i * 1.2566 + t * 0.5
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local tip = (UP + out * 0.22).Unit
			piece.part.CFrame = rooted(piece, at + out * 0.5 * a.u, tip, piece.size.Z)
		end
		local p = ((t + a.phase) % 2.4) / 2.4
		local call: Piece = a.data.call
		call.part.CFrame = CFrame.new(a.ground + UP * 0.15)
		call.scale = 0.9 + 1.3 * p
		call.fade = p
	end,
}

-- Reflect: three panes of mirror turn round them at chest height. A reflected hit flashes them round; used up,
-- they shatter.
shapes.Reflect = {
	cost = 3,
	build = function(a)
		for _ = 1, 3 do
			local pane = block(
				a,
				a.skin.accent:Lerp(a.skin.color, 0.3),
				Vector3.new(0.95, 1.35, 0.06) * a.u,
				0.35,
				nil,
				Enum.Material.Glass
			)
			pane.part.Reflectance = 0.3
		end
		a.data.spin = 0
		a.data.turned = 0
		a.data.full = math.max(a.amount, 1)
	end,
	step = function(a, t, dt)
		local center = chest(a)
		a.center = center
		a.data.spin = math.max(0, a.data.spin - dt * 3)
		a.data.turned += dt * (0.4 + 4 * a.data.spin)
		local left = math.clamp(a.amount / a.data.full, 0.4, 1)
		for i, piece in a.pieces do
			local angle = a.phase + i * 2.094 + a.data.turned
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local at = center + out * 1.1 * a.radius + UP * 0.1 * a.u * wobble(a, t + i, 1.1)
			piece.part.CFrame = CFrame.lookAt(at, at + out)
			piece.scale = 0.7 + 0.3 * left
		end
	end,
	pulse = function(a)
		a.boost = 1
		a.data.spin = 1
	end,
}

-- Regen: a soft glow breathes at the chest and motes of its school drift up round them; each tick of healing swells
-- it with a rise of motes.
shapes.Regen = {
	cost = 1,
	build = function(a)
		local orb = block(a, a.skin.glow, Vector3.one * 0.55 * a.u, 0.45, Enum.PartType.Ball)
		a.data.orb = orb
		a.data.lamp = lamp(a, orb.part, a.skin.glow, 7 * a.u, 0.8)
		local body = holder(a, Vector3.new(1.5 * a.radius, 1.4 * a.height, 1.5 * a.radius))
		a.data.body = body
		motes(a, body, {
			rate = 3,
			size = 0.2 * a.u,
			speed = NumberRange.new(0.3 * a.u, 0.7 * a.u),
			life = 1.6,
			accel = UP * 0.8 * a.u,
		})
	end,
	step = function(a, t)
		local at = chest(a)
		a.center = at
		local orb: Piece = a.data.orb
		orb.part.CFrame = CFrame.new(at)
		local breath = 0.5 + 0.5 * wobble(a, t, 2.2)
		orb.scale = 0.9 + 0.2 * breath
		a.data.lamp.mul = 0.75 + 0.35 * breath
		a.data.body.CFrame = CFrame.new(a.ground + UP * a.height * 0.85)
	end,
	pulse = function(a)
		a.boost = 1
		puff(a.model, a.center, a.skin.glow, 12, {
			rate = 0,
			size = 0.25 * a.u,
			speed = NumberRange.new(1.5 * a.u, 3 * a.u),
			life = 1,
			spread = 35,
			accel = UP * 1.5 * a.u,
			drag = 1.5,
		})
	end,
}

-- Interrupt: stunned. Motes reel round over the head round a sputtering glyph; the fizzled spell puffs into smoke.
shapes.Interrupt = {
	cost = 4,
	build = function(a)
		a.data.glyph = ring(a, 0.5 * a.u, a.skin.color, 0.25)
		for _ = 1, 3 do
			block(a, a.skin.glow, Vector3.one * 0.22 * a.u, 0, Enum.PartType.Ball)
		end
	end,
	step = function(a, t)
		local at = crown(a)
		a.center = at
		local glyph: Piece = a.data.glyph
		glyph.part.CFrame = toCamera(at) * CFrame.Angles(0, math.floor(t * 6) * 0.35, 0)
		glyph.fade = 0.2 + 0.5 * math.max(0, math.sin(t * 13 + a.phase))
		local tilt = CFrame.Angles(math.rad(15), 0, math.rad(-10))
		local i = 0
		for _, piece in a.pieces do
			if piece == glyph then
				continue
			end
			i += 1
			local angle = a.phase + i * 2.094 + t * 3.2
			local offset = tilt:VectorToWorldSpace(Vector3.new(math.cos(angle), 0, math.sin(angle))) * 0.62 * a.u
			piece.part.CFrame = CFrame.new(at + offset)
		end
	end,
	pulse = function(a)
		a.boost = 1
		puff(a.model, a.center, GREY, 8, {
			rate = 0,
			size = 0.7 * a.u,
			speed = NumberRange.new(0.8 * a.u, 1.6 * a.u),
			life = 0.9,
			spread = 180,
			texture = VfxKit.Textures.Smoke,
			glow = 0,
			drag = 2,
		})
	end,
}

-- Bond: a band of its school circles their waist, two leaves riding it; sharing a hit makes it flare.
shapes.Bond = {
	cost = 4,
	build = function(a)
		a.data.leaves = {}
		for _ = 1, 2 do
			table.insert(a.data.leaves, mesh(a, a.skin.piece, 0.45 * a.u, a.skin.color, 0.05, a.skin.material))
		end
		a.data.heads = {}
		for j = 1, 2 do
			local head = holder(a, Vector3.one * 0.1)
			trail(a, head, if j == 1 then a.skin.glow else a.skin.accent, 0.13 * a.u, 0.55)
			table.insert(a.data.heads, head)
		end
	end,
	step = function(a, t)
		local h = a.ground + UP * a.height * 0.6
		a.center = h
		local r = 0.95 * a.radius
		for j, head: BasePart in a.data.heads do
			local angle = a.phase + j * math.pi + t * (1.1 + 2 * a.boost)
			head.CFrame = CFrame.new(h + Vector3.new(math.cos(angle), 0.08 * math.sin(angle * 2), math.sin(angle)) * r)
			local leaf: Piece = a.data.leaves[j]
			local lead = angle + 0.45
			local out = Vector3.new(math.cos(lead), 0, math.sin(lead))
			local tangent = Vector3.new(-math.sin(lead), 0, math.cos(lead))
			leaf.part.CFrame = along(a.skin.piece, h + out * r, tangent)
		end
	end,
	pulse = function(a)
		a.boost = 1
	end,
}

-- Charges (Vitality, Momentum): one pip per charge circling them; spending them all sends the pips off.
local function pips(a: Aura, count: number)
	a.data.pips = {}
	for i = 1, count do
		local pip: Piece
		if a.kind == "Momentum" then
			pip = block(a, a.skin.accent, Vector3.one * 0.26 * a.u, 0, Enum.PartType.Ball)
			trail(a, pip.part, a.skin.glow, 0.16 * a.u, 0.35)
		else
			pip = mesh(a, a.skin.piece, 0.5 * a.u, a.skin.glow, 0.05)
		end
		a.data.pips[i] = pip
	end
end

local function pipStep(a: Aura, t: number, height: number, speed: number, radius: number)
	local h = a.ground + UP * a.height * height
	a.center = h
	for i, pip: Piece in a.data.pips do
		local angle = a.phase + i * 2.094 + t * speed
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local at = h + out * radius + UP * 0.15 * a.u * math.sin(t * 2 + i)
		pip.part.CFrame = if a.kind == "Momentum"
			then CFrame.new(at)
			else along(a.skin.piece, at, (UP + out * 0.3).Unit)
		local want = if i <= a.amount then 0 else 1
		pip.fade += (want - pip.fade) * 0.15
	end
end

shapes.Vitality = {
	cost = 3,
	build = function(a)
		pips(a, 3)
	end,
	step = function(a, t)
		pipStep(a, t, 0.32, 0.5, 0.95 * a.radius)
	end,
	update = function(a, amount)
		if amount > a.amount then
			a.boost = 1
		end
	end,
	finish = {
		Used = function(a)
			-- Spent: the charges spiral up into them and flash.
			local center = chest(a)
			for _, pip: Piece in a.data.pips do
				if shown(pip) then
					tween(
						pip.part,
						0.4,
						{ CFrame = CFrame.new(center), Transparency = 1, Size = pip.part.Size * 0.4 },
						Enum.EasingStyle.Quad,
						Enum.EasingDirection.In
					)
				end
			end
			task.delay(0.4, function()
				puff(a.model.Parent or a.model, center, a.skin.glow, 12, {
					rate = 0,
					size = 0.3 * a.u,
					speed = NumberRange.new(2 * a.u, 4 * a.u),
					life = 0.5,
					spread = 180,
					drag = 4,
				})
			end)
			return 0.5
		end,
	},
}

shapes.Momentum = {
	cost = 3,
	build = function(a)
		pips(a, 3)
	end,
	step = function(a, t)
		pipStep(a, t, 0.72, 2.4, 1.05 * a.radius)
	end,
	update = function(a, amount)
		if amount > a.amount then
			a.boost = 1
		end
	end,
	finish = {
		Used = function(a)
			-- Spent: the wisps streak off ahead of them with the spell.
			for _, pip: Piece in a.data.pips do
				if shown(pip) then
					tween(
						pip.part,
						0.35,
						{ CFrame = pip.part.CFrame + a.facing * 5 * a.u, Transparency = 1 },
						Enum.EasingStyle.Quad,
						Enum.EasingDirection.In
					)
				end
			end
			return 0.4
		end,
	},
}

-- Hasted / Delayed (initiative): chevrons slide over their dais, bright and forward for sooner, dull and back for
-- later, with sinking motes when slowed.
local function chevrons(a: Aura, tint: Color3)
	for _ = 1, 4 do
		block(a, tint, Vector3.new(0.17, 0.07, 0.85) * a.u, 0.15)
	end
end

local function chevronStep(a: Aura, t: number, forward: boolean, speed: number)
	local f = if forward then a.facing else -a.facing
	local side = f:Cross(UP)
	a.center = a.ground + UP * 0.3
	for k = 1, 2 do
		local p = ((t * speed + a.phase + k * 0.5) % 1)
		local tip = a.ground + UP * 0.1 + f * (-0.65 + 1.4 * p) * a.radius
		local visible = math.sin(p * math.pi)
		for s = -1, 1, 2 do
			local piece = a.pieces[(k - 1) * 2 + (if s < 0 then 1 else 2)]
			if piece then
				local arm = (-f * math.cos(math.rad(42)) + side * s * math.sin(math.rad(42))).Unit
				local center = tip + arm * piece.size.Z * 0.5
				piece.part.CFrame = CFrame.lookAt(center, center + arm)
				piece.fade = 1 - visible
			end
		end
	end
end

-- Focused (P16, Steady Roots; P17: gold, after the user's icon): a faint gold ward. A quiet ring on the dais and a
-- thin band round the waist that turns slowly, two star glints riding it. Shrugging off an interrupt (Used) makes it
-- dissipate: the rings swell and fade, the glints rise away and gold motes scatter. Reduced motion: it just fades.
local function focusGold(): Color3
	return color("Gold", Color3.fromRGB(227, 179, 65))
end

shapes.Focused = {
	cost = 5,
	build = function(a)
		local gold = focusGold()
		a.data.ring = ring(a, 0.95 * a.radius, gold, 0.6)
		a.data.band = ring(a, 1.05 * a.radius, gold, 0.7)
		a.data.glints = {}
		for i = 1, 2 do
			a.data.glints[i] = block(a, gold, Vector3.one * 0.16 * a.u, 0.2, Enum.PartType.Ball)
		end
		a.data.lamp = lamp(a, a.data.glints[1].part, gold, 5 * a.u, 0.4)
	end,
	step = function(a, t)
		local waist = a.ground + UP * a.height * 0.5
		a.center = waist
		local breath = 0.5 + 0.5 * math.sin(t * 1.4 + a.phase)
		local r: Piece = a.data.ring
		r.part.CFrame = CFrame.new(a.ground + UP * 0.1)
		r.fade = 0.2 * breath
		r.scale = 1 + 0.15 * a.boost
		local band: Piece = a.data.band
		local spin = a.phase + t * 0.6
		band.part.CFrame = CFrame.new(waist) * CFrame.Angles(0.14, spin, 0)
		band.fade = 0.25 * (1 - breath)
		band.scale = 1 + 0.15 * a.boost
		for i, glint: Piece in a.data.glints do
			local angle = spin + i * math.pi
			glint.part.CFrame = CFrame.new(
				waist + Vector3.new(math.cos(angle), 0.14 * math.sin(angle), math.sin(angle)) * 1.05 * a.radius
			)
			glint.scale = 0.8 + 0.3 * math.sin(t * 5 + i)
		end
	end,
	pulse = function(a)
		a.boost = 1
	end,
	finish = {
		Used = function(a)
			for _, piece in a.pieces do
				if shown(piece) then
					local part = piece.part
					local isRing = piece == a.data.ring or piece == a.data.band
					tween(part, 0.7, {
						Size = if isRing then part.Size * Vector3.new(1.8, 1, 1.8) else part.Size * 0.3,
						CFrame = if isRing then part.CFrame else part.CFrame + UP * 1.2 * a.u,
						Transparency = 1,
					})
				end
			end
			puff(a.model.Parent or a.model, a.center, focusGold(), 12, {
				rate = 0,
				size = 0.22 * a.u,
				speed = NumberRange.new(1 * a.u, 2.2 * a.u),
				life = 0.9,
				spread = 180,
				accel = UP * 0.8 * a.u,
				drag = 2,
			})
			return 0.8
		end,
	},
}

shapes.Hasted = {
	cost = 4,
	build = function(a)
		chevrons(a, a.skin.glow)
	end,
	step = function(a, t)
		chevronStep(a, t, true, 0.9)
	end,
}

shapes.Delayed = {
	cost = 4,
	build = function(a)
		chevrons(a, a.skin.dull)
		local body = holder(a, Vector3.new(1.4 * a.radius, 1.4 * a.height, 1.4 * a.radius))
		a.data.body = body
		motes(a, body, {
			rate = 2,
			size = 0.2 * a.u,
			speed = NumberRange.new(0.1 * a.u, 0.3 * a.u),
			life = 1.8,
			accel = -UP * 0.6 * a.u,
			tint = a.skin.dull,
			glow = 0.4,
		})
	end,
	step = function(a, t)
		chevronStep(a, t, false, 0.45)
		a.data.body.CFrame = CFrame.new(a.ground + UP * a.height * 0.9)
	end,
}

-- Evade: two thin bands of wind circle them in opposite ways (a ward: spent when it turns a spell aside).
shapes.Evade = {
	cost = 2,
	build = function(a)
		a.data.heads = {}
		for j = 1, 2 do
			local head = block(a, a.skin.accent, Vector3.one * 0.12 * a.u, 0.4, Enum.PartType.Ball)
			trail(a, head.part, if j == 1 then a.skin.accent else a.skin.glow, 0.14 * a.u, 0.6)
			a.data.heads[j] = head
		end
	end,
	step = function(a, t)
		a.center = chest(a)
		for j, head: Piece in a.data.heads do
			local h = a.ground + UP * a.height * (if j == 1 then 0.45 else 1.25)
			local way = if j == 1 then 1 else -1
			local angle = a.phase + j * 1.7 + way * t * 1.6
			local tilt = CFrame.Angles(math.rad(10 * way), 0, math.rad(-8 * way))
			head.part.CFrame = CFrame.new(
				h + tilt:VectorToWorldSpace(Vector3.new(math.cos(angle), 0, math.sin(angle))) * 1.15 * a.radius
			)
		end
	end,
}

-- Deflect: two small blades circle them at chest height (a ward: thrown out when it turns a spell aside).
shapes.Deflect = {
	cost = 2,
	build = function(a)
		for _ = 1, 2 do
			mesh(a, "Slash", 0.32 * a.u, a.skin.glow, 0.12)
		end
	end,
	step = function(a, t)
		local center = chest(a)
		a.center = center
		for j, piece in a.pieces do
			local angle = a.phase + j * math.pi + t * 1.3
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			local at = center + out * 1.15 * a.radius + UP * 0.15 * a.u * math.sin(angle * 2)
			piece.part.CFrame = CFrame.lookAt(at, at + tangent, (UP + out * 0.35).Unit)
		end
	end,
}

-- Guarded (a boss's stance): heavy plates hover in front of it, runes glowing in their faces.
shapes.Guarded = {
	cost = 6,
	build = function(a)
		a.data.plates = {}
		a.data.runes = {}
		for i = 1, 3 do
			a.data.plates[i] =
				block(a, color("SlateLight", GREY), Vector3.new(1.5, 2, 0.25) * a.u, 0, nil, Enum.Material.Slate)
			a.data.runes[i] = block(a, a.skin.glow, Vector3.new(0.12, 1.4, 0.05) * a.u, 0.1)
		end
	end,
	step = function(a, t)
		local center = a.ground + UP * a.height * 0.85
		a.center = center
		local side = a.facing:Cross(UP)
		local fan = { -38, 0, 38 }
		for i = 1, 3 do
			local angle = math.rad(fan[i])
			local dir = (a.facing * math.cos(angle) + side * math.sin(angle)).Unit
			local at = center + dir * 1.25 * a.radius + UP * 0.06 * a.u * wobble(a, t + i, 1.2)
			local frame = CFrame.lookAt(at, at + dir)
			a.data.plates[i].part.CFrame = frame
			a.data.runes[i].part.CFrame = frame * CFrame.new(0, 0, -0.16 * a.u)
			a.data.runes[i].fade = 0.25 * (0.5 + 0.5 * math.sin(t * 2.5 + i))
		end
	end,
}

-- Storm (a boss's storm): a thundercloud gathers over its head, flickering more as it charges.
shapes.Storm = {
	cost = 1,
	build = function(a)
		local cloud = holder(a, Vector3.new(2.4, 0.7, 2.4) * a.u)
		a.data.cloud = cloud
		a.data.rates = { 6, 2.5 }
		motes(a, cloud, {
			rate = 6,
			size = 2 * a.u,
			speed = NumberRange.new(0.1 * a.u, 0.4 * a.u),
			life = 2.2,
			texture = VfxKit.Textures.Smoke,
			tint = color("Storm", GREY),
			glow = 0,
		})
		motes(a, cloud, {
			rate = 2.5,
			size = 0.25 * a.u,
			speed = NumberRange.new(0.5 * a.u, 1 * a.u),
			life = 0.8,
			accel = -UP * 4 * a.u,
			spread = 15,
		})
		a.data.lamp = lamp(a, cloud, a.skin.glow, 12 * a.u, 0)
		a.data.flashAt = -10
		local piece = block(a, a.skin.glow, Vector3.one * 0.05, 1) -- keeps the loop's bookkeeping simple
		piece.fade = 1
	end,
	step = function(a, t, dt)
		local charge = math.clamp(a.amount / math.max(a.turns, 1), 0, 1)
		local at = crown(a) + UP * 0.6 * a.u
		a.center = at
		local cloud: BasePart = a.data.cloud
		cloud.CFrame = CFrame.new(at)
		cloud.Size = Vector3.new(2.4, 0.7, 2.4) * a.u * (0.6 + 0.6 * charge)
		for i, glow in a.glows do
			glow.rate = a.data.rates[i] * (0.4 + 0.6 * charge)
		end
		if math.random() < dt * (0.4 + 2 * charge) then
			a.data.flashAt = t
		end
		a.data.lamp.mul = 0.2 + 3 * math.exp(-(t - a.data.flashAt) * 12)
		a.data.lamp.brightness = 1
	end,
	finish = {
		Used = function(a)
			-- It breaks loose: a last flash and the cloud is spent.
			local l = a.data.lamp.light
			l.Brightness = 5
			VfxKit.tween(l, 0.5, { Brightness = 0 })
			puff(a.model.Parent or a.model, a.center, a.skin.glow, 14, {
				rate = 0,
				size = 0.35 * a.u,
				speed = NumberRange.new(3 * a.u, 6 * a.u),
				life = 0.5,
				spread = 180,
				drag = 3,
			})
			return 0.6
		end,
	},
}

-- Vulnerable (a boss laid open): shards of its broken guard drift loose round it over a cracked ring.
shapes.Vulnerable = {
	cost = 5,
	build = function(a)
		a.data.ring = ring(a, a.radius, color("HealthLow", a.skin.color), 0.35)
		for i = 1, 4 do
			mesh(a, "Shard", (1.1 + 0.2 * (i % 2)) * a.u, a.skin.dull, 0.12, a.skin.material)
		end
		local body = holder(a, Vector3.new(1.4 * a.radius, 1.4 * a.height, 1.4 * a.radius))
		a.data.body = body
		motes(a, body, {
			rate = 2,
			size = 0.2 * a.u,
			speed = NumberRange.new(0.1 * a.u, 0.3 * a.u),
			life = 1.4,
			accel = -UP * 1.5 * a.u,
			tint = color("HealthLow", a.skin.color),
		})
	end,
	step = function(a, t)
		local center = a.ground + UP * a.height * 0.8
		a.center = center
		a.data.body.CFrame = CFrame.new(center)
		local r: Piece = a.data.ring
		r.part.CFrame = CFrame.new(a.ground + UP * 0.12)
		r.fade = 0.25 + 0.25 * math.sin(t * 2.2 + a.phase)
		local i = 0
		for _, piece in a.pieces do
			if piece == r then
				continue
			end
			i += 1
			local angle = a.phase + i * 1.5708 + t * 0.25
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local h = UP * a.height * (0.35 + 0.45 * (i % 2)) + UP * 0.1 * a.u * math.sin(t + i)
			piece.part.CFrame = CFrame.new(a.ground + h + out * 1.15 * a.radius)
				* CFrame.Angles(t * 0.7 + i, t * 0.5, i)
		end
	end,
}

-- Charging (A batch 7): a charged attack winding up. Power gathers in front of the enemy: a bright core in a soft
-- shell, motes drawn in from all round and a glyph ring on the ground that tightens and quickens as the landing
-- nears (amount: rounds left, 0 = this round). Released, the core flashes and blasts out; broken, it sputters apart.
shapes.Charging = {
	cost = 4,
	build = function(a)
		a.data.core = block(a, a.skin.glow, Vector3.one * 0.55 * a.u, 0.1, Enum.PartType.Ball)
		a.data.shell = block(a, a.skin.color, Vector3.one * 1.1 * a.u, 0.72, Enum.PartType.Ball)
		a.data.ring = ring(a, a.radius * 1.25, a.skin.color, 0.3)
		a.data.inner = ring(a, a.radius * 0.8, a.skin.glow, 0.45)
		a.data.lamp = lamp(a, a.data.core.part, a.skin.glow, 10 * a.u, 1)
		local well = holder(a, Vector3.one * 3.2 * a.u)
		a.data.well = well
		local emitter = motes(a, well, {
			rate = 14,
			size = 0.16 * a.u,
			speed = NumberRange.new(2.2 * a.u, 3 * a.u),
			life = 0.55,
			drag = 0.5,
		})
		-- Drawn in: motes start on a sphere round the core and fly inward.
		emitter.Shape = Enum.ParticleEmitterShape.Sphere
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
		emitter.SpreadAngle = Vector2.zero
	end,
	step = function(a, t)
		local urgent = a.amount <= 0
		local heat = if urgent then 1 else 0.55
		local at = a.ground + UP * a.height * 0.95 + a.facing * a.radius * 1.1
		a.center = at
		local quick = if urgent then 2.2 else 1
		local core: Piece = a.data.core
		core.part.CFrame = CFrame.new(at)
		local beat = 0.5 + 0.5 * math.sin(t * 5 * quick + a.phase)
		core.scale = (0.75 + 0.35 * heat) * (0.92 + 0.16 * beat)
		local shell: Piece = a.data.shell
		shell.part.CFrame = CFrame.new(at)
		shell.scale = (0.8 + 0.4 * heat) * (1.05 - 0.1 * beat)
		a.data.well.CFrame = CFrame.new(at)
		a.data.lamp.mul = 0.6 + 0.9 * heat * (0.7 + 0.3 * beat)
		local r: Piece = a.data.ring
		r.part.CFrame = CFrame.new(a.ground + UP * 0.1) * CFrame.Angles(0, t * 0.6 * quick + a.phase, 0)
		r.scale = 1 - 0.18 * heat
		local inner: Piece = a.data.inner
		inner.part.CFrame = CFrame.new(a.ground + UP * 0.12) * CFrame.Angles(0, -t * 1.1 * quick, 0)
		inner.fade = 0.3 * (1 - beat)
		for _, glow in a.glows do
			glow.rate = 14 * (0.6 + 0.7 * heat)
		end
	end,
	finish = {
		Used = function(a)
			-- Released: a flash, the core blasts forward and a shock ring runs out over the ground.
			local l = a.data.lamp.light
			l.Brightness = 6
			VfxKit.tween(l, 0.45, { Brightness = 0 })
			local core: Piece = a.data.core
			VfxKit.tween(core.part, 0.1, { Size = core.part.Size * 2.2, Transparency = 0 })
			task.delay(0.1, function()
				if core.part.Parent then
					VfxKit.tween(core.part, 0.3, {
						CFrame = core.part.CFrame + a.facing * 4 * a.u,
						Size = core.part.Size * 0.3,
						Transparency = 1,
					}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
			end)
			local shell: Piece = a.data.shell
			VfxKit.tween(shell.part, 0.35, { Size = shell.part.Size * 2.4, Transparency = 1 })
			for _, name in { "ring", "inner" } do
				local piece: Piece = a.data[name]
				VfxKit.tween(
					piece.part,
					0.45,
					{ Size = piece.part.Size * 1.8, Transparency = 1 },
					Enum.EasingStyle.Quart
				)
			end
			puff(a.model.Parent or a.model, a.center, a.skin.glow, 18, {
				rate = 0,
				size = 0.3 * a.u,
				speed = NumberRange.new(4 * a.u, 8 * a.u),
				life = 0.45,
				spread = 180,
				drag = 4,
				texture = a.skin.mote,
			})
			return 0.5
		end,
		Broken = function(a)
			-- Broken by a freeze or a stun: the core sputters, gutters grey and bursts into dull sparks.
			local core: Piece = a.data.core
			local l = a.data.lamp.light
			for i = 0, 3 do
				task.delay(i * 0.07, function()
					if core.part.Parent then
						core.part.Transparency = if i % 2 == 0 then 0.7 else 0.1
						l.Brightness = if i % 2 == 0 then 0.2 else 2
					end
				end)
			end
			task.delay(0.3, function()
				if not core.part.Parent then
					return
				end
				l.Brightness = 0
				for _, piece in a.pieces do
					VfxKit.tween(piece.part, 0.35, {
						Color = a.skin.dull,
						Transparency = 1,
						Size = piece.part.Size * 0.5,
					})
				end
				puff(a.model.Parent or a.model, a.center, a.skin.dull, 16, {
					rate = 0,
					size = 0.3 * a.u,
					speed = NumberRange.new(2.5 * a.u, 5 * a.u),
					life = 0.6,
					spread = 180,
					drag = 3,
					accel = -UP * 6 * a.u,
				})
				puff(a.model.Parent or a.model, a.center, GREY, 6, {
					rate = 0,
					size = 0.8 * a.u,
					speed = NumberRange.new(0.5 * a.u, 1.2 * a.u),
					life = 0.9,
					spread = 180,
					texture = VfxKit.Textures.Smoke,
					glow = 0,
					drag = 2,
				})
			end)
			return 0.75
		end,
	},
}

-- The loop -------------------------------------------------------------------------------------------------------

local function eased(x: number): number
	-- back-out: overshoots a touch as it forms
	local c = 1.4
	local y = x - 1
	return 1 + (c + 1) * y ^ 3 + c * y ^ 2
end

local function render(a: Aura, t: number, dt: number)
	if a.state ~= "live" or a.cost == 0 then
		return
	end
	a.grow = math.min(1, (t - a.born) / StatusFx.FormSeconds)
	a.boost = math.max(0, a.boost - dt * 2.2)
	a.quiet += (a.quietTarget - a.quiet) * math.min(1, dt * 6)
	a.shape.step(a, t, dt)
	local g = eased(a.grow)
	local vis = math.clamp(a.grow * 1.6, 0, 1) * (1 - a.quiet)
	local swell = 1 + 0.3 * a.boost
	for _, piece in a.pieces do
		local size = piece.size * math.max(0.05, piece.scale * (0.2 + 0.8 * g) * swell)
		piece.part.Size = size
		local seen = (1 - piece.clear * (1 - 0.6 * a.boost)) * (1 - piece.fade) * vis
		piece.part.Transparency = 1 - math.clamp(seen, 0, 1)
	end
	for _, glow in a.glows do
		glow.emitter.Rate = glow.rate * a.calm * vis * (1 + a.boost)
	end
	for _, l in a.lamps do
		l.light.Brightness = l.brightness * l.mul * vis * (1 + a.boost)
	end
	for _, tr in a.trails do
		tr.Enabled = vis > 0.3
	end
end

-- Draws one aura. A shape that fails is taken down (its status still shows on the HUD) and the others carry on.
local function drawn(fx: Fx, a: Aura, t: number, dt: number)
	local ok, err = pcall(render, a, t, dt)
	if not ok then
		warn(`StatusFx: {a.kind} on {a.id} failed and was taken down: {err}`)
		a.state = "failed"
		a.model:Destroy()
		fx.parts -= a.cost
	end
end

local function frame(dt: number)
	local camera = workspace.CurrentCamera
	if camera then
		local cf = camera.CFrame
		eye = cf.Position
		camRight = flat(cf.RightVector, Vector3.xAxis)
	end
	local t = os.clock()
	local any = false
	for _, fx in states do
		for _, a in fx.auras do
			any = true
			drawn(fx, a, t, dt)
		end
		for a in fx.passing do
			any = true
			drawn(fx, a, t, dt)
		end
	end
	if not any and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function startLoop()
	if not loop then
		loop = RunService.Heartbeat:Connect(frame)
	end
end

-- Crowding: the most important statuses on a fighter stay loud. Over the head, only CrownSlots show (side by side);
-- round the body, the first LoudBody stay full and the rest go quiet. Particles thin out as more pile up.
local function layout(fx: Fx, id: string)
	local mine: { Aura } = {}
	for _, a in fx.auras do
		if a.id == id and a.state == "live" then
			table.insert(mine, a)
		end
	end
	table.sort(mine, function(x, y)
		return x.info.rank < y.info.rank
	end)
	local crowns, bodies = 0, 0
	for _, a in mine do
		if a.info.layer == "Crown" then
			crowns += 1
		end
	end
	local shownCrowns = math.min(crowns, StatusArt.CrownSlots)
	local crownIndex = 0
	for _, a in mine do
		a.calm = 1 / (1 + 0.25 * (#mine - 1))
		if a.info.layer == "Crown" then
			crownIndex += 1
			a.slots = shownCrowns
			a.slot = math.min(crownIndex, shownCrowns)
			a.quietTarget = if crownIndex <= StatusArt.CrownSlots then 0 else 1
		elseif a.info.layer == "Body" then
			bodies += 1
			a.quietTarget = if bodies <= StatusArt.LoudBody then 0 else 0.6
		else
			a.quietTarget = 0
		end
	end
end

-- The fighter's place and size, read once (fighters stand still).
local function place(view: any, a: Aura): boolean
	local ground, height = ArenaView.groundPoint(view, a.id)
	if not ground then
		return false
	end
	a.ground = ground
	a.height = height
	a.u = height / 3
	a.radius = 0.62 * height
	local cast = ArenaView.castFrame(view, a.id)
	a.facing = if cast then flat(cast.LookVector, Vector3.zAxis) else Vector3.zAxis
	a.center = ground + UP * height
	return true
end

-- Builds an aura's pieces if the budget has room (else it waits, unseen, and is built when room frees up). True when
-- it is built.
local function build(fx: Fx, a: Aura): boolean
	if a.cost > 0 then
		return true
	end
	if fx.parts + a.shape.cost > StatusFx.MaxParts then
		return false
	end
	a.shape.build(a)
	a.cost = a.shape.cost
	a.born = os.clock() -- forms in once it shows
	fx.parts += a.cost
	return true
end

local function create(
	fx: Fx,
	view: any,
	id: string,
	kind: string,
	school: string,
	w: { amount: number, turns: number, stacks: number }
): Aura?
	local shape = shapes[kind]
	local info = StatusArt.Statuses[kind]
	if not (shape and info and fx.folder) then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = `Status{kind}`
	local a: Aura = {
		key = keyOf(id, kind),
		id = id,
		kind = kind,
		info = info,
		skin = skinOf(school),
		model = model,
		pieces = {},
		glows = {},
		lamps = {},
		trails = {},
		cost = 0,
		amount = w.amount,
		turns = w.turns,
		stacks = w.stacks,
		born = os.clock(),
		grow = 0,
		boost = 0,
		quiet = 0,
		quietTarget = 0,
		calm = 1,
		slot = 1,
		slots = 1,
		state = "live",
		ground = Vector3.zero,
		height = 3,
		u = 1,
		radius = 1.86,
		facing = Vector3.zAxis,
		center = Vector3.zero,
		phase = math.random() * math.pi * 2,
		data = {},
		shape = shape,
	}
	if not place(view, a) then
		return nil
	end
	build(fx, a)
	model.Parent = fx.folder
	return a
end

local function stateOf(view: any): Fx?
	local folder = ArenaView.effectsFolder(view)
	local fx = states[view]
	if fx and (fx.battleId ~= view.battleId or fx.folder ~= folder) then
		for _, a in fx.auras do
			a.model:Destroy()
		end
		for a in fx.passing do
			a.model:Destroy()
		end
		states[view] = nil
		fx = nil
	end
	if not folder or not view.battleId then
		return nil
	end
	if not fx then
		fx = {
			battleId = view.battleId,
			folder = folder,
			auras = {},
			sources = {},
			endings = {},
			ended = {},
			passing = {},
			parts = 0,
			reduce = false,
		}
		states[view] = fx
	end
	return fx
end

-- Call every frame with the snapshot as the screen shows it. Statuses that appeared form in, those that changed
-- update, those that are gone end (Used / Broken from the round's notes, else Expired).
function StatusFx.sync(view: any, snapshot: BattleSnapshot?, reduce: boolean?)
	local fx = stateOf(view)
	if not fx then
		return
	end
	fx.reduce = reduce == true
	if not snapshot or snapshot.battleId ~= view.battleId then
		return
	end
	local want: { [string]: { id: string, kind: string, amount: number, turns: number, stacks: number } } = {}
	for _, p in snapshot.participants do
		-- A batch 7: a charge winding up shows as Charging, in its spell's school.
		local charging = p.charging
		if p.health > 0 and charging then
			local key = keyOf(p.id, "Charging")
			local rounds = math.max(0, charging.landsRound - snapshot.round)
			want[key] = { id = p.id, kind = "Charging", amount = rounds, turns = rounds, stacks = 1 }
			local spell = SpellConfig.ById[charging.spellId]
			if spell and not fx.auras[key] then
				fx.sources[key] = spell.school
			end
		end
		if p.health > 0 then
			for _, status in p.statuses do
				if StatusArt.shows(status) and shapes[status.kind] then
					local key = keyOf(p.id, status.kind)
					local w = want[key]
					if w then
						w.amount += status.amount
						w.turns = math.max(w.turns, status.turnsLeft or 0)
						w.stacks += 1
					else
						want[key] = {
							id = p.id,
							kind = status.kind,
							amount = status.amount,
							turns = status.turnsLeft or 0,
							stacks = 1,
						}
					end
				end
			end
		end
	end
	local changed: { [string]: boolean } = {}
	for key, a in fx.auras do
		if not want[key] then
			finish(fx, a, fx.endings[key] or "Expired")
			if a.cost > 0 then
				fx.ended[key] = os.clock()
			end
			fx.auras[key] = nil
			fx.endings[key] = nil
			changed[a.id] = true
		end
	end
	-- The most important statuses in the battle get the budget first.
	local order: { string } = {}
	for key in want do
		table.insert(order, key)
	end
	table.sort(order, function(x, y)
		local rx, ry = StatusArt.Statuses[want[x].kind].rank, StatusArt.Statuses[want[y].kind].rank
		if rx ~= ry then
			return rx < ry
		end
		return x < y
	end)
	for _, key in order do
		local w = want[key]
		local a = fx.auras[key]
		if not a then
			local school = fx.sources[key] or StatusArt.Statuses[w.kind].school
			local made = create(fx, view, w.id, w.kind, school, w)
			if made then
				fx.auras[key] = made
				changed[w.id] = true
				startLoop()
			end
		else
			if a.amount ~= w.amount or a.stacks ~= w.stacks or a.turns ~= w.turns then
				if a.shape.update and a.cost > 0 then
					a.shape.update(a, w.amount, w.stacks)
				end
				a.amount, a.stacks, a.turns = w.amount, w.stacks, w.turns
			end
			if a.state == "live" and a.cost == 0 and build(fx, a) then
				changed[a.id] = true
			end
		end
	end
	for id in changed do
		layout(fx, id)
	end
end

-- A round starts playing: remember which school placed each status and how the ones that end in it end.
function StatusFx.note(view: any, events: { CombatTypes.PresentationEvent })
	local fx = stateOf(view)
	if not fx then
		return
	end
	fx.sources = {}
	fx.endings = {}
	for _, n in StatusArt.notes(events) do
		local key = keyOf(n.targetId, n.status)
		if n.what == "Applied" then
			if n.school then
				fx.sources[key] = n.school
			end
			fx.endings[key] = nil
		else
			fx.endings[key] = n.what
		end
	end
end

local function auraOf(view: any, id: string, kind: string): Aura?
	local fx = stateOf(view)
	local a = fx and fx.auras[keyOf(id, kind)]
	return if a and a.state == "live" then a else nil
end

-- A status ticked or was hit (a burn burns, a frozen turn is lost, a mirror reflects...): its aura flares. True when
-- the aura shows it: it is on screen, or it just ended doing this (a mark going off, the last charge spent).
function StatusFx.pulse(view: any, id: string, kind: string): boolean
	local a = auraOf(view, id, kind)
	if not a then
		local fx = stateOf(view)
		local ended = fx and fx.ended[keyOf(id, kind)]
		return ended ~= nil and os.clock() - ended < 0.5
	end
	if a.cost == 0 then
		return false -- over the budget: nothing on screen to flare
	end
	if a.shape.pulse then
		a.shape.pulse(a)
	else
		a.boost = 1
	end
	return true
end

-- A status landed on someone. A new aura forms in by itself (sync); one already there (refreshed, stacked) flares.
function StatusFx.land(view: any, id: string, kind: string)
	local a = auraOf(view, id, kind)
	if a and os.clock() - a.born > StatusFx.FormSeconds then
		StatusFx.pulse(view, id, kind)
	end
end

-- A status that didn't take (a freeze shrugged off): its shape starts to form, greyed, and falls apart. True when
-- it showed.
function StatusFx.resist(view: any, id: string, kind: string): boolean
	local fx = stateOf(view)
	if not fx then
		return false
	end
	local a = create(fx, view, id, kind, StatusArt.Statuses[kind] and StatusArt.Statuses[kind].school or "Tempest", {
		amount = 1,
		turns = 1,
		stacks = 1,
	})
	if not a then
		return false
	end
	if a.cost == 0 then
		a.model:Destroy()
		return false
	end
	for _, piece in a.pieces do
		piece.part.Color = piece.part.Color:Lerp(GREY, 0.7)
	end
	fx.passing[a] = true -- drawn by the loop, but no status of the snapshot's
	startLoop()
	task.delay(0.4, function()
		fx.passing[a] = nil
		finish(fx, a, "Broken")
	end)
	return true
end

-- Test hooks (the Studio harness): every aura alive, and the parts in use.
function StatusFx.debug(view: any): ({ [string]: Aura }, number)
	local fx = stateOf(view)
	if not fx then
		return {}, 0
	end
	return fx.auras, fx.parts
end

return StatusFx
