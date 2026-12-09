--!strict
-- Zephyr's signature looks (A: VFX overhaul; batch 5). Owner: A.
-- Zephyr is air in motion: streamlines that curl, race and spiral (unseen motes trailing ribbons of wind), rings of
-- pressed air, grit torn off the dais, feathers riding the gusts and haze that turns. Its turquoise is sky seen through
-- wind and its white is the air itself; its light is steady. Its blows cut and buffet (a blade of wind, a gale, a
-- cyclone, a sky lord's spear); its gifts are wind at an ally's back and a veil or a wheel of wind round them. The
-- boost, the hex, the stun and the wards these spells place play in their looks (EffectPlan's ownStatus), and a ward
-- plays in its look again when it takes a hit; the Momentum a spell builds keeps its own look (StatusVisuals). The
-- launch sound is the plan's (it plays as the flight or strike starts); a look adds the sounds of what lands.

local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local LookKit = require("./LookKit")
local VfxKit = require("./VfxKit")

type Context = LookKit.Context
type Look = LookKit.Look

local WHITE, UP = LookKit.WHITE, LookKit.UP
local T = VfxKit.Textures
local burst, particles, stream, hand, fly = LookKit.burst, LookKit.particles, LookKit.stream, LookKit.hand, LookKit.fly
local hit, facing, retire, gather, pool, afterglow, haze, climb, scatter =
	LookKit.hit,
	LookKit.facing,
	LookKit.retire,
	LookKit.gather,
	LookKit.pool,
	LookKit.afterglow,
	LookKit.haze,
	LookKit.climb,
	LookKit.scatter
local DAIS_TOP, FLAT = LookKit.DAIS_TOP, LookKit.FLAT
local RING, SLASH, SHARD, LANCE =
	VfxKit.MeshSizes.Ring, VfxKit.MeshSizes.Slash, VfxKit.MeshSizes.Shard, VfxKit.MeshSizes.Lance
local RING_UNIT = RING.X / 2 -- a ring mesh's radius at scale 1

local DUST = Color3.fromRGB(176, 164, 146) -- grit the wind tears off the dais
local CLOUD = Color3.fromRGB(228, 236, 242) -- cloud and haze
local STONE = Color3.fromRGB(122, 118, 112) -- chips a cyclone or a downburst tears up
local SPENT = Color3.fromRGB(112, 134, 146) -- air with the force gone out of it: a hex's chevrons, a shrugged-off stun
local FEATHER = Color3.fromRGB(240, 244, 246) -- lit, not glowing (a glowing white feather is a blot)

local SKY_HEIGHT = 7 -- times the stage: Cyclone's wheel of cloud turns this far above the enemy row's aim points
local SOVEREIGN_HEIGHT = 10 -- times the stage: the Sky Sovereign towers over the enemy row
local SOVEREIGN_BACK = 5 -- times the stage: how far behind the target's dais it hangs in the sky
local SOVEREIGN_LIFT = 2.2 -- times the stage: how far above the floor its whirlwind ends
local SOVEREIGN_FLIGHT = EffectPlan.Visuals.zephyr_sky_sovereign.travel -- its spear's flight

local looks: { [string]: Look } = {}

-- Turquoise toward the white of the air.
local function wind(ctx: Context, k: number): Color3
	return ctx.color:Lerp(ctx.glow, k)
end

-- How tall the target stands above its dais (its aim height).
local function stature(ctx: Context): number
	return math.max(ctx.to.Y - ctx.ground.Y, 2)
end

local function flat(v: Vector3, fallback: Vector3): Vector3
	local level = Vector3.new(v.X, 0, v.Z)
	return if level.Magnitude > 1e-3 then level.Unit else fallback
end

-- The way the target faces (toward the arena's middle and the other side), flat.
local function ahead(ctx: Context): Vector3
	local frame = ArenaView.castFrame(ctx.view, ctx.cue.toId)
	return flat(if frame then frame.LookVector else ctx.from - ctx.to, Vector3.zAxis)
end

-- The way a gust from the caster blows at the target, flat (into the target's face when there is no caster).
local function downwind(ctx: Context): Vector3
	return flat(ctx.to - ctx.from, -ahead(ctx))
end

-- Across the screen at `at`: the camera's right, flat.
local function across(ctx: Context, at: Vector3): Vector3
	return flat(CFrame.lookAt(LookKit.eye(ctx), at).RightVector, Vector3.xAxis)
end

-- A frame at `at` whose up runs along `direction`: a ring on it faces along it, a burst on it flies along it.
local function pointing(at: Vector3, direction: Vector3): CFrame
	return CFrame.lookAt(at, at + direction) * CFrame.Angles(-math.rad(90), 0, 0)
end

-- Lays a cylinder (its axis is X) from `a` to `b`.
local function span(piece: BasePart, a: Vector3, b: Vector3, width: number)
	local length = (b - a).Magnitude
	if length < 1e-3 then
		piece.Size = Vector3.new(0.05, width, width)
		piece.CFrame = CFrame.new(a)
		return
	end
	piece.Size = Vector3.new(length, width, width)
	piece.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
end

-- A glowing ellipsoid (a block with a sphere mesh: a ball part is always round).
local function ellipsoid(ctx: Context, color: Color3, size: Vector3, cframe: CFrame): BasePart
	local piece = VfxKit.part(ctx.root, color, size, cframe)
	local shape = Instance.new("SpecialMesh")
	shape.MeshType = Enum.MeshType.Sphere
	shape.Parent = piece
	return piece
end

-- A ring of air whose axis is `cframe`'s up, growing from radius `from` to `to` as it fades from `clear` (fainter than
-- VfxKit's shockwave ring: puffs of pressed air, not blasts).
local function puff(
	ctx: Context,
	cframe: CFrame,
	color: Color3,
	from: number,
	to: number,
	seconds: number,
	clear: number
)
	local ring = VfxKit.mesh(ctx.root, "Ring", from / RING_UNIT, color, cframe)
	ring.Transparency = clear
	VfxKit.tween(ring, seconds, { Size = RING * (to / RING_UNIT), Transparency = 1 })
	retire({ ring }, seconds + 0.05, false)
end

-- A streamline: an unseen mote runs along `path` (u from 0 to 1) over `seconds`, setting off after `wait`, and leaves a
-- ribbon of wind `width` studs wide that fades over `life` seconds. Zephyr draws its air with these.
local function streak(
	ctx: Context,
	path: (number) -> Vector3,
	seconds: number,
	width: number,
	color: Color3,
	life: number,
	wait: number?
): BasePart
	local mote = VfxKit.part(ctx.root, color, Vector3.one * 0.1, CFrame.new(path(0)))
	mote.Transparency = 1
	local ribbon = VfxKit.trail(mote, color, width, life, ctx.color)
	ribbon.Transparency = NumberSequence.new(0.25, 1)
	ribbon.Enabled = false
	local function run()
		ribbon.Enabled = true
		VfxKit.animate(ctx.root, seconds, function(alpha)
			mote.CFrame = CFrame.new(path(alpha))
		end)
	end
	local delay = wait or 0
	if delay > 0 then
		task.delay(delay, run)
	else
		run()
	end
	retire({ mote }, delay + seconds + life + 0.05, false)
	return mote
end

-- `count` streamlines that spiral up round `at`, from `radius` at the bottom to `top` at `height`, `turns` times round
-- over `seconds` (each sets off a little after the last). Reduce motion keeps half.
local function whirl(
	ctx: Context,
	at: Vector3,
	count: number,
	radius: number,
	top: number,
	height: number,
	turns: number,
	seconds: number,
	width: number,
	color: Color3,
	life: number
)
	local n = if ctx.reduce then math.max(1, math.ceil(count / 2)) else count
	local turn = math.random() * math.pi * 2
	local way = if math.random() < 0.5 then -1 else 1
	for i = 1, n do
		local phase = turn + i * math.pi * 2 / n
		streak(ctx, function(u: number): Vector3
			local angle = phase + way * u * turns * math.pi * 2
			local r = radius + (top - radius) * u
			return at + Vector3.new(math.cos(angle) * r, height * u, math.sin(angle) * r)
		end, seconds, width, color, life, (i - 1) * seconds * 0.12)
	end
end

-- A mote that circles `center()` (read every frame, so it can follow a moving figure) at `radius` for `seconds`, `turns`
-- times a second (negative: the other way), tilted by `tilt`, leaving a short ribbon: air spinning round a body. Half
-- as fast with reduce motion.
local function orbit(
	ctx: Context,
	center: () -> Vector3,
	radius: number,
	turns: number,
	seconds: number,
	width: number,
	color: Color3,
	life: number,
	phase: number,
	tilt: CFrame?
): BasePart
	local rate = turns * math.pi * 2 * (if ctx.reduce then 0.5 else 1)
	local function at(time: number): Vector3
		local angle = phase + time * rate
		local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		return center() + (if tilt then tilt:VectorToWorldSpace(offset) else offset)
	end
	local mote = VfxKit.part(ctx.root, color, Vector3.one * 0.1, CFrame.new(at(0)))
	mote.Transparency = 1
	local ribbon = VfxKit.trail(mote, color, width, life, ctx.color)
	ribbon.Transparency = NumberSequence.new(0.25, 1)
	VfxKit.animate(ctx.root, seconds, function(alpha)
		mote.CFrame = CFrame.new(at(alpha * seconds))
	end)
	retire({ mote }, seconds + life + 0.05, false)
	return mote
end

type Flight = { out: Vector3, yaw: number, seed: number, spin: number }

-- Feathers riding the wind: thrown out from `at` up to `reach` away, then drifting down, rocking, as they fade.
local function feathers(ctx: Context, at: Vector3, count: number, reach: number, seconds: number)
	local n = if ctx.reduce then math.max(1, math.ceil(count / 2)) else count
	local rng = Random.new()
	local pieces: { BasePart } = {}
	local flights: { Flight } = {}
	for i = 1, n do
		local length = 0.75 * ctx.stage * rng:NextNumber(0.8, 1.2)
		local feather = VfxKit.mesh(ctx.root, "Petal", 1, FEATHER, CFrame.new(at))
		feather.Material = Enum.Material.SmoothPlastic
		feather.Size = Vector3.new(0.24, 0.04, 1) * length
		local out = rng:NextUnitVector()
		out = Vector3.new(out.X, math.abs(out.Y) * 0.6 + 0.3, out.Z).Unit
		pieces[i] = feather
		flights[i] = {
			out = out * reach * rng:NextNumber(0.6, 1),
			yaw = rng:NextNumber(0, math.pi * 2),
			seed = rng:NextNumber(0, 10),
			spin = rng:NextNumber(-2, 2),
		}
	end
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local throw = 1 - (1 - math.min(alpha * 2.5, 1)) ^ 2
		local fall = math.max(alpha - 0.25, 0) ^ 1.3 * 1.8 * ctx.stage
		for i, feather in pieces do
			local f = flights[i]
			local rock = if ctx.reduce then 0.3 else math.sin(f.seed + alpha * 11) * 0.7
			feather.CFrame = CFrame.new(at + f.out * throw - UP * fall)
				* CFrame.Angles(0, f.yaw + f.spin * alpha, 0)
				* CFrame.Angles(rock, 0, rock * 0.6)
			feather.Transparency = math.clamp((alpha - 0.65) / 0.35, 0, 1)
		end
	end)
	retire(pieces, seconds + 0.05, false)
end

-- Grit and dust torn off the dais at `at`, blown along `along` (or out all round, low over the dais).
local function dust(ctx: Context, at: Vector3, count: number, along: Vector3?)
	haze(burst(ctx, if along then pointing(at, along) else CFrame.new(at), DUST, {
		count = ctx.count(count),
		speed = if along then NumberRange.new(5, 10) else NumberRange.new(3, 6),
		size = 1.1,
		life = 1.1,
		texture = T.Smoke,
		glow = 0,
		spread = if along then 35 else 88,
		drag = 2,
		spin = 60,
	}))
end

-- A chevron of light: two bars meeting at `tip`, pointing along `point`, its arms swept back to each `side`.
local function chevron(
	ctx: Context,
	tip: Vector3,
	point: Vector3,
	side: Vector3,
	size: number,
	width: number,
	color: Color3
): { BasePart }
	local arms: { BasePart } = {}
	for i, sign in { -1, 1 } do
		local tail = tip + (side * sign - point).Unit * size
		arms[i] =
			VfxKit.part(ctx.root, color, Vector3.new(width, width, size + width), CFrame.lookAt((tip + tail) / 2, tail))
	end
	return arms
end

-- A ribbon of wind, two strands twisting round each other, from the caster's hand to the target over `seconds`.
-- Returns how long until it arrives (0 when the caster is the target, so what it brings forms at once).
local function send(ctx: Context, seconds: number): number
	if not ctx.cue.fromId or ctx.cue.fromId == ctx.cue.toId then
		return 0
	end
	local from = hand(ctx)
	local to = ctx.to
	if (to - from).Magnitude < 1 then
		return 0
	end
	local side = flat((to - from):Cross(UP), Vector3.xAxis)
	for k = 1, 2 do
		streak(ctx, function(u: number): Vector3
			local r = 0.5 * ctx.stage * math.sin(math.pi * u)
			local angle = k * math.pi + u * math.pi * 4
			return from:Lerp(to, u)
				+ UP * math.sin(math.pi * u) * 1.2 * ctx.stage
				+ side * math.cos(angle) * r
				+ UP * math.sin(angle) * r
		end, seconds, 0.16 * ctx.scale, if k == 1 then WHITE else wind(ctx, 0.3), 0.3)
	end
	return seconds
end

-- The cast every Zephyr spell shares: streamlines spiral in from the dais's rim round the caster and up into the hand,
-- grit skirls off the dais, a ring of air spreads over it, and the hand flashes in a ring of pressed air as the rune
-- finishes.
local function cast(ctx: Context, count: number): (Vector3, number)
	local at = hand(ctx)
	local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
	gather(ctx, at, wind(ctx, 0.6), 5, draw)
	local n = if ctx.reduce then math.max(2, count - 2) else count
	local turn = math.random() * math.pi * 2
	local way = if math.random() < 0.5 then -1 else 1
	local radius = DAIS_TOP + 0.4
	for i = 1, n do
		local phase = turn + i * math.pi * 2 / n
		streak(ctx, function(u: number): Vector3
			local angle = phase + way * u * math.pi * 2.4
			local r = radius * (1 - 0.88 * u)
			return ctx.ground:Lerp(at, u * u) + Vector3.new(math.cos(angle) * r, 0.3, math.sin(angle) * r)
		end, draw * 0.85, 0.16 * ctx.scale, wind(ctx, 0.6), 0.3, draw * 0.12 * (i - 1) / n)
	end
	dust(ctx, ctx.ground + UP * 0.3, 8)
	VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, ctx.scale, 3.4 * ctx.scale, draw + 0.3)
	task.delay(draw, function()
		VfxKit.flash(ctx.root, at, wind(ctx, 0.6), 0.7 * ctx.scale, 0.25, ctx.reduce)
		VfxKit.ring(ctx.root, facing(ctx, at), WHITE, 0.4, 2 * ctx.scale, 0.3)
	end)
	return at, draw
end

-- Zephyr: Wind Blade. A crescent of wind forms face-on in the caster's hand and spins up; it flies flat and fast with
-- contrails off its tips and two echoes behind it, popping the air into rings as it passes; it cuts across the enemy in
-- a white slash with the air bursting round them, and the wind runs on past them, scoring two lines into the dais.
looks.WindBlade = {
	school = "Zephyr",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 4)
			local blade = VfxKit.mesh(ctx.root, "Slash", 0.05, wind(ctx, 0.4), facing(ctx, at))
			blade.Transparency = 0.15
			VfxKit.animate(ctx.root, draw, function(alpha)
				local grow = 1 - (1 - alpha) ^ 2
				blade.Size = SLASH * math.max(0.45 * ctx.scale * grow, 0.05)
				local spin = if ctx.reduce then 0 else alpha * alpha * 16
				blade.CFrame = facing(ctx, at) * CFrame.Angles(0, spin, 0)
			end)
			task.delay(draw, function()
				retire({ blade }, 0.05)
			end)
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local seconds = ctx.cue.duration
			-- Rolled well over, so the battle camera sees its face, not its edge.
			local roll = math.rad(if math.random() < 0.5 then -35 else 35)
			local start = CFrame.lookAt(ctx.from, ctx.to) * CFrame.Angles(0, 0, roll)
			-- A white edge on a turquoise crescent, and two fainter echoes a beat behind.
			local layers = {
				{ size = 0.8, color = WHITE, clear = 0.05, lag = 0 },
				{ size = 1, color = ctx.color, clear = 0.35, lag = 0 },
				{ size = 0.9, color = wind(ctx, 0.3), clear = 0.6, lag = 0.05 },
				{ size = 0.8, color = wind(ctx, 0.5), clear = 0.75, lag = 0.1 },
			}
			for i, layer in layers do
				local blade = VfxKit.mesh(ctx.root, "Slash", layer.size * s, layer.color, start)
				blade.Transparency = 1
				local pieces: { BasePart } = { blade }
				local tips: { BasePart } = {}
				local function tipAt(frame: CFrame, k: number): CFrame
					return frame * CFrame.new((k * 2 - 3) * SLASH.X * 0.45 * layer.size * s, 0, SLASH.Z * 0.2 * s)
				end
				if i == 1 then
					-- Contrails off its tips.
					for k = 1, 2 do
						local tip = VfxKit.part(ctx.root, WHITE, Vector3.one * 0.1, tipAt(start, k))
						tip.Transparency = 1
						VfxKit.trail(tip, WHITE, 0.14 * s, 0.3, ctx.color)
						tips[k] = tip
						table.insert(pieces, tip)
					end
				end
				task.delay(layer.lag, function()
					blade.Transparency = layer.clear
					fly(ctx, 0.4 * ctx.stage, function(frame, alpha)
						local f = frame * CFrame.Angles(0, 0, roll)
						blade.CFrame = f
						for k, tip in tips do
							tip.CFrame = tipAt(f, k)
						end
						if alpha >= 1 then
							VfxKit.tween(blade, 0.1, { Transparency = 1 })
						end
					end)
				end)
				task.delay(seconds + layer.lag + 0.1, function()
					retire(pieces, 0.35, false)
				end)
			end
			-- The air in its path pops into rings as it passes.
			for k = 1, 3 do
				task.delay(seconds * k / 4, function()
					local at = ctx.from:Lerp(ctx.to, k / 4) + UP * math.sin(math.pi * k / 4) * 0.4 * ctx.stage
					puff(ctx, pointing(at, ctx.to - ctx.from), wind(ctx, 0.5), 0.4 * s, 1.1 * s, 0.25, 0.5)
				end)
			end
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local along = flat(ctx.to - ctx.from, Vector3.zAxis)
			local side = along:Cross(UP)
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 1.2)
			-- The cut: a white line sweeps across them, tilted like the blade, in a turquoise glow, then thins away.
			local tilt = math.rad((15 + math.random() * 20) * (if math.random() < 0.5 then -1 else 1))
			local cutAcross = CFrame.fromAxisAngle(along, tilt):VectorToWorldSpace(side)
			local length = 4.2 * s
			local from = ctx.to - cutAcross * length / 2
			local cuts = {
				VfxKit.part(ctx.root, WHITE, Vector3.one * 0.1, CFrame.new(from)),
				VfxKit.part(ctx.root, ctx.color, Vector3.one * 0.1, CFrame.new(from)),
			}
			cuts[2].Transparency = 0.55
			VfxKit.animate(ctx.root, 0.4, function(alpha)
				local sweep = math.min(alpha / 0.22, 1)
				local reach = math.max(length * (1 - (1 - sweep) ^ 3), 0.1)
				local thin = 1 - math.clamp((alpha - 0.3) / 0.7, 0, 1)
				for k, cut in cuts do
					local w = math.max((if k == 1 then 0.14 else 0.45) * s * thin, 0.01)
					cut.Size = Vector3.new(w, w, reach)
					cut.CFrame = CFrame.lookAt(from + cutAcross * reach / 2, from + cutAcross * length)
				end
			end)
			retire(cuts, 0.45, false)
			-- A crescent sweep face-on over the cut, so it reads from any seat.
			local view = (LookKit.eye(ctx) - ctx.to).Unit
			local normal = (view - cutAcross * view:Dot(cutAcross)).Unit
			local sweep =
				VfxKit.mesh(ctx.root, "Slash", 0.8 * s, wind(ctx, 0.5), CFrame.fromMatrix(ctx.to, cutAcross, normal))
			sweep.Transparency = 0.2
			VfxKit.tween(sweep, 0.3, { Size = SLASH * 1.3 * s, Transparency = 1 })
			retire({ sweep }, 0.35, false)
			-- The air bursts round them.
			local air = VfxKit.part(ctx.root, ctx.color, Vector3.one * 1.5 * s, CFrame.new(ctx.to), Enum.PartType.Ball)
			air.Material = Enum.Material.ForceField
			VfxKit.tween(air, 0.4, { Size = Vector3.one * 7 * s, Transparency = 1 })
			retire({ air }, 0.45, false)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6.5 * s, 0.4)
			VfxKit.flash(ctx.root, ctx.to, wind(ctx, 0.6), 1 * s, 0.2, ctx.reduce)
			-- The wind runs on through them and past.
			local n = if ctx.reduce then 3 else 6
			for i = 1, n do
				local offset = side * (math.random() - 0.5) * 2.4 * ctx.stage
					+ UP * (math.random() - 0.3) * 1.6 * ctx.stage
				local start = ctx.to + offset - along * 1.5 * ctx.stage
				streak(ctx, function(u: number): Vector3
					return start + along * 8 * ctx.stage * u + offset * 0.6 * u
				end, 0.3, 0.12 * s, WHITE, 0.25, (i - 1) * 0.02)
			end
			-- Two scores in the dais where the blade's wind ran over it.
			for _, k in { -1, 1 } do
				local mid = ctx.ground + UP * 0.04 + side * k * 0.55 * ctx.stage
				local score = VfxKit.part(
					ctx.root,
					wind(ctx, 0.2),
					Vector3.new(0.12 * ctx.stage, 0.04, DAIS_TOP * 1.5),
					CFrame.lookAt(mid, mid + along)
				)
				score.Transparency = 0.15
				VfxKit.tween(score, 1.3, { Transparency = 1, Color = ctx.color })
				retire({ score }, 1.35, false)
			end
			dust(ctx, ctx.ground + UP * 0.3, 10, along)
			afterglow(ctx, ctx.to, ctx.color, 10, 1.4, 0.8, true)
			VfxKit.shake(0.2 * ctx.power, 0.25, ctx.reduce)
		end,
	},
}

-- Zephyr: Tailwind. Three braided streamlines carry a bright mote to the ally. The wind arrives at their back and rushes
-- on past them toward the foe, wraps them in a spiral, and chevrons flash forward over the floor in front of them (they
-- act sooner) while light climbs them (their next spell hits harder) and a breeze keeps circling their feet.
looks.Tailwind = {
	school = "Zephyr",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local _, draw = cast(ctx, 3)
			feathers(ctx, ctx.ground + UP * 0.6, 3, 1.6 * ctx.stage, draw + 0.6)
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local seconds = ctx.cue.duration
			local lead = VfxKit.part(ctx.root, WHITE, Vector3.one * 0.35 * s, CFrame.new(ctx.from), Enum.PartType.Ball)
			VfxKit.trail(lead, WHITE, 0.3 * s, 0.25, ctx.color)
			LookKit.light(lead, ctx.color, 8 * s, 1.4)
			local pieces: { BasePart } = { lead }
			local strands: { BasePart } = {}
			for i = 1, 3 do
				local strand = VfxKit.part(ctx.root, WHITE, Vector3.one * 0.1, CFrame.new(ctx.from))
				strand.Transparency = 1
				VfxKit.trail(strand, if i == 1 then WHITE else wind(ctx, 0.3), 0.13 * s, 0.4, ctx.color)
				strands[i] = strand
				table.insert(pieces, strand)
			end
			fly(ctx, 1.4 * ctx.stage, function(frame, alpha)
				lead.CFrame = frame
				local r = 0.7 * s * math.sin(math.pi * alpha) + 0.05
				local spin = alpha * (if ctx.reduce then 4 else 12)
				for i, strand in strands do
					local angle = spin + i * math.pi * 2 / 3
					strand.CFrame = frame * CFrame.new(math.cos(angle) * r, math.sin(angle) * r, 0.3 * s)
				end
			end)
			task.delay(seconds, function()
				retire(pieces, 0.45)
			end)
		end,
		Status = function(ctx)
			local s = ctx.scale
			local stage = ctx.stage
			local body = stature(ctx)
			local forward = ahead(ctx)
			local right = forward:Cross(UP)
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 1.35)
			-- The wind arrives at their back and rushes on past them toward the foe.
			local n = if ctx.reduce then 3 else 6
			for i = 1, n do
				local lateral = ((i - 0.5) / n - 0.5) * 2
				local h = body * (0.25 + 0.8 * math.random())
				local start = ctx.ground + UP * h - forward * 5 * stage + right * lateral * 1.4 * stage
				local stop = ctx.ground + UP * (h + 0.5 * stage) + forward * 6 * stage + right * lateral * 2 * stage
				streak(ctx, function(u: number): Vector3
					return start:Lerp(stop, u) + UP * math.sin(math.pi * u) * 0.5 * stage
				end, 0.45, 0.14 * s, WHITE, 0.35, (i - 1) * 0.04)
			end
			-- It wraps them.
			whirl(
				ctx,
				ctx.ground + UP * 0.2,
				3,
				1.6 * stage,
				1.1 * stage,
				body * 1.5,
				1.5,
				0.7,
				0.13 * s,
				wind(ctx, 0.5),
				0.35
			)
			-- Chevrons flash forward over the floor in front of them: they act sooner.
			for k = 1, 3 do
				task.delay(0.1 + (k - 1) * 0.12, function()
					local tip = ctx.ground + UP * 0.35 + forward * (0.6 + 1.1 * k) * stage
					local arms = chevron(
						ctx,
						tip,
						forward,
						right,
						1.3 * stage,
						0.2 * stage,
						if k == 3 then WHITE else wind(ctx, 0.3)
					)
					for _, arm in arms do
						VfxKit.tween(arm, 0.5, { CFrame = arm.CFrame + forward * 1.2 * stage, Transparency = 1 })
					end
					retire(arms, 0.55, false)
				end)
			end
			-- Their next spell hits harder: light climbs them and motes rise through them.
			climb(ctx, ctx.ground + UP * 0.2, ctx.color, 1.8 * s, body * 1.6, 0.75)
			burst(ctx, CFrame.new(ctx.ground + UP * 0.5), WHITE, {
				count = ctx.count(14),
				speed = NumberRange.new(2, 4),
				size = 0.2,
				life = 1,
				spread = 25,
				drag = 0.5,
			})
			-- A breeze keeps circling their feet.
			for k = 1, 2 do
				orbit(ctx, function(): Vector3
					return ctx.ground + UP * 0.4 * k
				end, (1.7 - 0.2 * k) * stage, if k == 1 then 1.2 else -1.4, 1.5, 0.12 * s, WHITE, 0.4, k * 2)
			end
			feathers(ctx, ctx.to - forward * stage, 3, 2.4 * stage, 1.6)
			afterglow(ctx, ctx.to, ctx.color, 10, 1.4, 1.2, true)
		end,
	},
}

-- Zephyr: Headwind. The caster's hand pushes out a ring of pressed air; a broad gust front flies at the enemy, growing,
-- with streamlines running behind its rim. The gale blows into their face: streamlines part round their body while
-- rings of pressure break on their front and grit is torn off their dais, and dull chevrons sink over their head (their
-- next spell is weaker and they act later).
looks.Headwind = {
	school = "Zephyr",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 3)
			local toward = flat(ctx.to - at, Vector3.zAxis)
			task.delay(draw * 0.55, function()
				VfxKit.ring(
					ctx.root,
					pointing(at + toward * 0.6 * ctx.stage, toward),
					wind(ctx, 0.4),
					0.3 * ctx.scale,
					1.4 * ctx.scale,
					draw * 0.45 + 0.1
				)
			end)
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local seconds = ctx.cue.duration
			local front = VfxKit.mesh(ctx.root, "Ring", 0.5 * s / RING_UNIT, wind(ctx, 0.4), CFrame.new(ctx.from))
			front.Transparency = 0.2
			local pieces: { BasePart } = { front }
			local n = if ctx.reduce then 4 else 7
			local lines: { BasePart } = {}
			local start = CFrame.lookAt(ctx.from, ctx.to)
			for i = 1, n do
				local angle = i * math.pi * 2 / n
				local line = VfxKit.part(
					ctx.root,
					WHITE,
					Vector3.one * 0.1,
					start * CFrame.new(math.cos(angle) * 0.4 * s, math.sin(angle) * 0.4 * s, 0.6 * s)
				)
				line.Transparency = 1
				VfxKit.trail(line, WHITE, 0.11 * s, 0.3, ctx.color)
				lines[i] = line
				table.insert(pieces, line)
			end
			fly(ctx, 0.5 * ctx.stage, function(frame, alpha)
				local r = (0.5 + 1.4 * alpha) * s
				front.Size = RING * (r / RING_UNIT)
				front.CFrame = frame * CFrame.Angles(math.rad(90), 0, 0)
				local turn = alpha * 1.5
				for i, line in lines do
					local angle = turn + i * math.pi * 2 / n
					line.CFrame = frame * CFrame.new(math.cos(angle) * r * 0.8, math.sin(angle) * r * 0.8, 0.6 * s)
				end
			end)
			task.delay(seconds, function()
				retire(pieces, 0.35)
			end)
		end,
		Status = function(ctx)
			local s = ctx.scale
			local stage = ctx.stage
			local body = stature(ctx)
			local dir = downwind(ctx)
			local right = dir:Cross(UP)
			local center = ctx.ground + UP * body * 0.6
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 0.7)
			-- The gale blows into their face for a moment: streamlines rush at them and part round their body.
			local n = if ctx.reduce then 5 else 11
			for i = 1, n do
				local lateral = ((i - 0.5) / n - 0.5) * 2
				local side = if lateral >= 0 then 1 else -1
				local h = (math.random() - 0.45) * body * 1.3
				local start = center - dir * 6 * stage + right * lateral * 1.5 * stage + UP * h
				local push = side * 1.4 * stage * (1 - 0.55 * math.abs(lateral))
				streak(ctx, function(u: number): Vector3
					local near = math.exp(-((u - 0.48) / 0.13) ^ 2)
					return start + dir * 12.5 * stage * u + right * push * near + UP * near * 0.3 * stage
				end, 0.42, 0.12 * s, WHITE, 0.3, (i - 1) / n * 0.7 + math.random() * 0.08)
			end
			-- Pressure breaks on their front in rings.
			for k = 0, 2 do
				task.delay(k * 0.22, function()
					VfxKit.ring(
						ctx.root,
						pointing(center - dir * 1.1 * stage, dir),
						wind(ctx, 0.35),
						0.8 * s,
						3 * s,
						0.35
					)
				end)
			end
			-- Grit torn off their dais and blown on behind them.
			dust(ctx, ctx.ground + UP * 0.3, 12, dir)
			task.delay(0.35, function()
				dust(ctx, ctx.ground + UP * 0.3, 8, dir)
			end)
			-- Weakened and slowed: dull chevrons sink over their head.
			local crown = ctx.to + UP * (0.5 * body + 1.4 * stage)
			local sideways = across(ctx, crown)
			for k = 1, 3 do
				task.delay(0.2 + (k - 1) * 0.12, function()
					local tip = crown + UP * (1.3 - 0.55 * k) * stage
					local arms = chevron(
						ctx,
						tip,
						-UP,
						sideways,
						0.75 * stage,
						0.13 * stage,
						if k == 3 then wind(ctx, 0.3) else SPENT
					)
					for _, arm in arms do
						VfxKit.tween(arm, 0.7, { CFrame = arm.CFrame - UP * 0.9 * stage, Transparency = 1 })
					end
					retire(arms, 0.75, false)
				end)
			end
			pool(ctx, ctx.ground, DAIS_TOP, 1.4, { wind(ctx, 0.2), SPENT, SPENT }, 0.55)
			VfxKit.shake(0.1, 0.6, ctx.reduce)
		end,
	},
}

-- A veil of wind round the target: bands of air circle them at four heights (alternate bands the other way) inside a
-- sheer haze that turns round them, glints swirling in it. `fast` whips it round (a ward taking a hit).
local function veil(ctx: Context, hold: number, fast: boolean)
	local s = ctx.scale
	local stage = ctx.stage
	local body = stature(ctx)
	local radius = 1.55 * stage
	local turns = if fast then 2.6 else 1.1
	local bands = if ctx.reduce then 2 else 4
	for k = 1, bands do
		local h = body * (0.15 + 1.5 * k / bands)
		local way = if k % 2 == 0 then -1 else 1
		for j = 0, 1 do
			orbit(
				ctx,
				function(): Vector3
					return ctx.ground + UP * h
				end,
				radius * (1.05 - 0.07 * k),
				way * turns,
				hold,
				0.11 * s,
				if j == 0 then WHITE else wind(ctx, 0.4),
				if fast then 0.25 else 0.4,
				j * math.pi + k
			)
		end
	end
	local column = VfxKit.part(
		ctx.root,
		ctx.color,
		Vector3.new(body * 1.8, radius * 2, radius * 2),
		CFrame.new(ctx.ground + UP * body * 0.95) * FLAT,
		Enum.PartType.Cylinder
	)
	column.Material = Enum.Material.ForceField
	column.Transparency = 1
	VfxKit.tween(column, 0.25, { Transparency = 0.55 })
	task.delay(math.max(hold - 0.3, 0.1), function()
		VfxKit.tween(column, 0.35, { Transparency = 1, Size = column.Size * Vector3.new(1.1, 1.25, 1.25) })
	end)
	local glints = stream(ctx, column, WHITE, 14, {
		count = 0,
		speed = NumberRange.new(0.5, 1.5),
		size = 0.18,
		life = 0.9,
		drag = 1,
		spin = 180,
	})
	task.delay(hold, function()
		glints.Enabled = false
	end)
	retire({ column }, hold + 1, false)
	VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, radius * 0.6, radius * 1.4, 0.5)
end

-- The veil takes a hit: it whips round and the spell's force is flung off it on both sides, curling past them.
local function veilTurns(ctx: Context)
	local s = ctx.scale
	local stage = ctx.stage
	local forward = ahead(ctx)
	local right = forward:Cross(UP)
	VfxKit.sound(ctx.root, "SfxWindBlade", ctx.to, 1.4)
	veil(ctx, 0.75, true)
	local n = if ctx.reduce then 2 else 4
	for _, sign in { -1, 1 } do
		for k = 1, n do
			local level = ctx.to + UP * (k - (n + 1) / 2) * 0.55 * stage
			local a = level + forward * 3 * stage + right * sign * 0.4 * stage
			local b = level + right * sign * 2.6 * stage
			local c = level - forward * 3.5 * stage + right * sign * 4.5 * stage
			streak(ctx, function(u: number): Vector3
				return a:Lerp(b, u):Lerp(b:Lerp(c, u), u)
			end, 0.32, 0.13 * s, WHITE, 0.3, k * 0.025)
		end
	end
	VfxKit.flash(ctx.root, ctx.to, wind(ctx, 0.6), 0.9 * s, 0.2, ctx.reduce)
	VfxKit.ring(ctx.root, facing(ctx, ctx.to), WHITE, 0.8, 3.8 * s, 0.3)
	feathers(ctx, ctx.to, 4, 2.6 * stage, 1.3)
end

-- Zephyr: Wind Veil. Two loops of air circle the caster's hand; a twisting ribbon of wind runs to the ally and wraps them
-- in a veil (bands of air at four heights in a sheer turning haze). When it takes a hit the veil whips round and the
-- spell's force is flung off it on both sides: they simply aren't where it struck.
looks.WindVeil = {
	school = "Zephyr",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 3)
			for k = 1, 2 do
				orbit(
					ctx,
					function(): Vector3
						return at
					end,
					0.55 * ctx.stage,
					1.6,
					draw,
					0.1 * ctx.scale,
					WHITE,
					0.3,
					k * math.pi,
					CFrame.Angles(0.35 * (k * 2 - 3), 0, 0.2)
				)
			end
		end,
		Status = function(ctx)
			if ctx.cue.pulse then
				veilTurns(ctx)
				return
			end
			local wait = send(ctx, 0.3)
			task.delay(wait, function()
				VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 1.5)
				veil(ctx, 1.5, false)
				feathers(ctx, ctx.to, 2, 1.8 * ctx.stage, 1.4)
			end)
		end,
	},
}

-- A wheel of wind round the target: three crescent vanes chase each other round them at chest height inside a tilted
-- ring, flaring out from tight, and a breeze circles the dais under them; it holds `hold`, then spreads and fades.
-- `fast` spins it hard (a ward taking a hit).
local function wheel(ctx: Context, hold: number, fast: boolean)
	local s = ctx.scale
	local stage = ctx.stage
	local body = stature(ctx)
	local center = ctx.ground + UP * body * 0.8
	local radius = 1.9 * stage
	local tilt = CFrame.Angles(math.rad(10), 0, math.rad(-8))
	local rate = (if fast then 3 else 1.2) * math.pi * 2 * (if ctx.reduce then 0.5 else 1)
	local vanes: { BasePart } = {}
	for k = 1, 3 do
		local vane =
			VfxKit.mesh(ctx.root, "Slash", 0.5 * s, if k == 1 then WHITE else wind(ctx, 0.35), CFrame.new(center))
		vanes[k] = vane
	end
	local gyro = VfxKit.mesh(ctx.root, "Ring", radius / RING_UNIT, ctx.color, CFrame.new(center) * tilt)
	local total = hold + 0.35
	local function place(time: number)
		local open = 1 - (1 - math.min(time / 0.25, 1)) ^ 3
		local fade = math.clamp((time - hold) / 0.35, 0, 1)
		local r = radius * (0.45 + 0.55 * open) * (1 + 0.35 * fade)
		for k, vane in vanes do
			local angle = time * rate + k * math.pi * 2 / 3
			local out = tilt:VectorToWorldSpace(Vector3.new(math.cos(angle), 0, math.sin(angle)))
			local along = tilt:VectorToWorldSpace(Vector3.new(-math.sin(angle), 0, math.cos(angle)))
			local p = center + out * r
			vane.CFrame = CFrame.lookAt(p, p + along, out)
			vane.Transparency = 0.2 + 0.8 * fade
		end
		gyro.Size = RING * (r * 1.12 / RING_UNIT)
		local wobble = if ctx.reduce then 0 else time * 3
		gyro.CFrame = CFrame.new(center) * tilt * CFrame.Angles(math.sin(wobble) * 0.12, 0, math.cos(wobble) * 0.12)
		gyro.Transparency = 0.35 + 0.65 * fade
	end
	place(0)
	for _, vane in vanes do
		VfxKit.trail(vane, wind(ctx, 0.4), 0.3 * s, 0.18, ctx.color)
	end
	VfxKit.animate(ctx.root, total, function(alpha)
		place(alpha * total)
	end)
	local pieces = table.clone(vanes)
	table.insert(pieces, gyro)
	retire(pieces, total + 0.25, false)
	orbit(ctx, function(): Vector3
		return ctx.ground + UP * 0.3
	end, 1.8 * stage, if fast then -2.4 else -1, hold, 0.12 * s, WHITE, 0.35, 0)
end

-- The wheel takes a hit: it spins hard and flings a vane off toward the foe, carrying the spell with it.
local function deflects(ctx: Context)
	local s = ctx.scale
	local stage = ctx.stage
	local body = stature(ctx)
	local forward = ahead(ctx)
	VfxKit.sound(ctx.root, "SfxWindBlade", ctx.to, 0.9)
	wheel(ctx, 0.6, true)
	local from = ctx.ground + UP * body * 0.8 + forward * 1.9 * stage
	local to = from + forward * 13 * stage + UP * 1.5 * stage
	local direction = (to - from).Unit
	local roll = math.rad(if math.random() < 0.5 then -25 else 25)
	local thrown = VfxKit.mesh(ctx.root, "Slash", 0.6 * s, WHITE, CFrame.lookAt(from, to) * CFrame.Angles(0, 0, roll))
	VfxKit.trail(thrown, ctx.color, 0.5 * s, 0.3, ctx.color)
	task.delay(0.12, function()
		VfxKit.animate(ctx.root, 0.45, function(alpha)
			local p = from:Lerp(to, alpha ^ 1.4)
			thrown.CFrame = CFrame.lookAt(p, p + direction) * CFrame.Angles(0, 0, roll)
			thrown.Size = SLASH * (0.6 + 0.8 * alpha) * s
			thrown.Transparency = math.clamp((alpha - 0.6) / 0.4, 0, 1)
		end)
	end)
	retire({ thrown }, 0.65, false)
	VfxKit.flash(ctx.root, ctx.to, wind(ctx, 0.6), 1 * s, 0.2, ctx.reduce)
	VfxKit.ring(ctx.root, pointing(from, forward), WHITE, 0.6, 3.2 * s, 0.3)
end

-- Zephyr: Deflection. Three small vanes of wind wheel round the caster's hand; a twisting ribbon of wind runs to the
-- ally and a wheel of wind turns round them (three crescent vanes inside a tilted ring). When it takes a hit the wheel
-- spins hard and flings a vane off toward the foe, carrying the spell onto another enemy.
looks.Deflection = {
	school = "Zephyr",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 4)
			local vanes: { BasePart } = {}
			for k = 1, 3 do
				vanes[k] = VfxKit.mesh(
					ctx.root,
					"Slash",
					0.22 * ctx.scale,
					if k == 1 then WHITE else wind(ctx, 0.4),
					CFrame.new(at)
				)
			end
			local rate = (if ctx.reduce then 0.6 else 2) * math.pi * 2
			VfxKit.animate(ctx.root, draw, function(alpha)
				local r = 0.9 * ctx.stage * (0.4 + 0.6 * alpha)
				for k, vane in vanes do
					local angle = alpha * draw * rate + k * math.pi * 2 / 3
					local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
					local p = at + out * r
					vane.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(angle), 0, math.cos(angle)), out)
				end
			end)
			task.delay(draw, function()
				retire(vanes, 0.05)
			end)
		end,
		Status = function(ctx)
			if ctx.cue.pulse then
				deflects(ctx)
				return
			end
			local wait = send(ctx, 0.3)
			task.delay(wait, function()
				VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 1.2)
				wheel(ctx, 1.4, false)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, 1, 5 * ctx.scale, 0.45)
			end)
		end,
	},
}

-- Zephyr: Gale Force. Air is drawn in from all round and pressed into a ball in the caster's hand; it shoots at the
-- enemy, popping rings of shocked air behind it, and bursts on them in a concussion that blows on through them. Their
-- spell is torn from their grasp: a whirl closes round their head and scraps of its glyph are flung off downwind (a stun
-- they shrug off is a whirl that comes apart in a few dull wisps).
looks.GaleForce = {
	school = "Zephyr",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 4)
			local s = ctx.scale
			local ball = VfxKit.part(ctx.root, ctx.color, Vector3.one * 2.4 * s, CFrame.new(at), Enum.PartType.Ball)
			ball.Material = Enum.Material.ForceField
			ball.Transparency = 0.15
			VfxKit.tween(ball, draw, { Size = Vector3.one * 0.6 * s }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(draw, function()
				retire({ ball }, 0.05)
			end)
			-- Air drawn in from all round and pressed into it.
			local rng = Random.new()
			local n = if ctx.reduce then 2 else 4
			for i = 1, n do
				local axis = rng:NextUnitVector()
				local e1 = axis:Cross(if math.abs(axis.Y) > 0.9 then Vector3.xAxis else UP).Unit
				local e2 = axis:Cross(e1)
				local phase = rng:NextNumber(0, math.pi * 2)
				streak(ctx, function(u: number): Vector3
					local angle = phase + u * math.pi * 1.6
					return at + (e1 * math.cos(angle) + e2 * math.sin(angle)) * 2.2 * s * (1 - u)
				end, draw * 0.7, 0.11 * s, WHITE, 0.25, draw * 0.25 * (i - 1) / n)
			end
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local seconds = ctx.cue.duration
			local core = VfxKit.part(ctx.root, WHITE, Vector3.one * 0.5 * s, CFrame.new(ctx.from), Enum.PartType.Ball)
			local shell =
				VfxKit.part(ctx.root, ctx.color, Vector3.one * 1.2 * s, CFrame.new(ctx.from), Enum.PartType.Ball)
			shell.Material = Enum.Material.ForceField
			VfxKit.trail(core, wind(ctx, 0.4), 0.5 * s, 0.2, ctx.color)
			LookKit.light(core, ctx.color, 10 * s, 1.6)
			local pieces: { BasePart } = { core, shell }
			local spirals: { BasePart } = {}
			local start = CFrame.lookAt(ctx.from, ctx.to)
			for i = 1, 3 do
				local angle = i * math.pi * 2 / 3
				local mote = VfxKit.part(
					ctx.root,
					WHITE,
					Vector3.one * 0.1,
					start * CFrame.new(math.cos(angle) * 0.75 * s, math.sin(angle) * 0.75 * s, 0)
				)
				mote.Transparency = 1
				VfxKit.trail(mote, WHITE, 0.09 * s, 0.25, ctx.color)
				spirals[i] = mote
				table.insert(pieces, mote)
			end
			local popped = 0
			fly(ctx, 0.3 * ctx.stage, function(frame, alpha)
				core.CFrame = frame
				shell.CFrame = frame
				for i, mote in spirals do
					local angle = alpha * (if ctx.reduce then 6 else 18) + i * math.pi * 2 / 3
					mote.CFrame = frame * CFrame.new(math.cos(angle) * 0.75 * s, math.sin(angle) * 0.75 * s, 0)
				end
				-- A ring of shocked air pops off behind it every fifth of the way.
				local due = math.floor(alpha * 5)
				while popped < due do
					popped += 1
					VfxKit.ring(ctx.root, frame * CFrame.Angles(math.rad(90), 0, 0), WHITE, 0.5 * s, 1.7 * s, 0.25)
				end
			end, "accelerate")
			task.delay(seconds, function()
				retire(pieces, 0.3)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local dir = downwind(ctx)
			local right = dir:Cross(UP)
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 0.9)
			local blast =
				VfxKit.part(ctx.root, ctx.color, Vector3.one * 1.2 * s, CFrame.new(ctx.to), Enum.PartType.Ball)
			blast.Material = Enum.Material.ForceField
			-- It swells fast but fades late, so the shell is seen at its full size.
			VfxKit.tween(blast, 0.45, { Size = Vector3.one * 9 * s }, Enum.EasingStyle.Quart)
			VfxKit.tween(blast, 0.5, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			retire({ blast }, 0.55, false)
			VfxKit.flash(ctx.root, ctx.to, wind(ctx, 0.6), 1.2 * s, 0.22, ctx.reduce)
			for k = 0, 1 do
				task.delay(k * 0.08, function()
					VfxKit.ring(ctx.root, facing(ctx, ctx.to), WHITE, 0.6, (4.5 + 1.5 * k) * s, 0.35)
				end)
			end
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 7 * s, 0.4)
			-- The gale blows on through them.
			local n = if ctx.reduce then 4 else 8
			for i = 1, n do
				local offset = right * (math.random() - 0.5) * 2.6 * ctx.stage
					+ UP * (math.random() - 0.35) * 1.8 * ctx.stage
				local start = ctx.to + offset * 0.5
				streak(ctx, function(u: number): Vector3
					return start + dir * 7.5 * ctx.stage * u + offset * u
				end, 0.32, 0.12 * s, WHITE, 0.25, (i - 1) * 0.015)
			end
			dust(ctx, ctx.ground + UP * 0.3, 14, dir)
			afterglow(ctx, ctx.to, ctx.color, 10, 1.4, 0.8, true)
			VfxKit.shake(0.3 * ctx.power, 0.3, ctx.reduce)
		end,
		Status = function(ctx)
			local s = ctx.scale
			local stage = ctx.stage
			local body = stature(ctx)
			local head = ctx.to + UP * 0.5 * body
			local dir = downwind(ctx)
			local resisted = ctx.cue.resisted == true
			VfxKit.sound(ctx.root, "SfxWindBlade", head, if resisted then 1.5 else 1.15)
			-- A whirl closes round their head.
			local spin = if resisted then 0.45 else 1.1
			local rings = if ctx.reduce then 2 else 3
			for k = 1, rings do
				orbit(
					ctx,
					function(): Vector3
						return head
					end,
					(0.85 + 0.22 * k) * stage,
					if k % 2 == 0 then -1.8 else 2.1,
					spin,
					0.14 * s,
					if resisted then SPENT else WHITE,
					0.3,
					k * 2.1,
					CFrame.Angles(math.rad(14 * k), 0, math.rad(-9 * k))
				)
			end
			if resisted then
				-- It doesn't take: the whirl comes apart in a few dull wisps.
				task.delay(spin, function()
					burst(ctx, CFrame.new(head), SPENT, {
						count = ctx.count(8),
						speed = NumberRange.new(2, 4),
						size = 0.2,
						life = 0.5,
						drag = 2,
					})
				end)
				return
			end
			-- Their spell is torn from their grasp: its glyph flares over their head, is caught in the whirl and blown off
			-- downwind with scraps of it whirling round their head.
			local rng = Random.new()
			local glyph =
				VfxKit.mesh(ctx.root, "Ring", 0.2 * stage / RING_UNIT, WHITE, facing(ctx, head + UP * 0.4 * stage))
			glyph.Transparency = 0.15
			local scraps: { BasePart } = {}
			local seeds: { number } = {}
			local count = if ctx.reduce then 4 else 8
			for i = 1, count do
				local scrap = VfxKit.part(
					ctx.root,
					if i % 2 == 0 then ctx.color else WHITE,
					Vector3.new(0.75, 0.07, 0.5) * stage,
					CFrame.new(head)
				)
				scrap.Transparency = 0.1
				scraps[i] = scrap
				seeds[i] = rng:NextNumber(0, math.pi * 2)
			end
			local total = 1.2
			local glyphAt = facing(ctx, head + UP * 0.4 * stage)
			VfxKit.animate(ctx.root, total, function(alpha)
				local time = alpha * total
				local fling = math.clamp((time - 0.45) / 0.75, 0, 1)
				-- The glyph opens out, shudders in the whirl, then tumbles away downwind, shrinking.
				local open = math.clamp(time / 0.25, 0, 1)
				local spread = (0.2 + 1.1 * open * (1 - 0.7 * fling)) * stage
				glyph.Size = RING * (spread / RING_UNIT)
				glyph.CFrame = glyphAt
						* CFrame.Angles(math.sin(time * 30) * 0.12 * (1 - fling), 0, 0)
						* CFrame.Angles(fling * 2.4, fling * 3, 0)
					+ dir * fling ^ 1.5 * 8 * stage
					+ UP * fling * 1.2 * stage
				glyph.Transparency = 0.15 + 0.85 * math.clamp((fling - 0.3) / 0.7, 0, 1)
				for i, scrap in scraps do
					local seed = seeds[i]
					local angle = seed + time * 9
					local r = (0.9 + 0.3 * math.sin(seed * 3)) * stage
					local circle =
						Vector3.new(math.cos(angle) * r, math.sin(seed + time * 4) * 0.4 * stage, math.sin(angle) * r)
					local away = dir * fling ^ 1.5 * 7 * stage + UP * fling * 1.5 * stage
					scrap.CFrame = CFrame.new(head + circle * (1 - 0.4 * fling) + away)
						* CFrame.Angles(time * 7 + seed, time * 5, seed)
					scrap.Transparency = 0.1 + 0.9 * math.clamp((fling - 0.5) / 0.5, 0, 1)
				end
			end)
			retire(scraps, total + 0.05, false)
			retire({ glyph }, total + 0.05, false)
			haze(burst(ctx, CFrame.new(head), CLOUD, {
				count = ctx.count(8),
				speed = NumberRange.new(1, 3),
				size = 1,
				life = 1,
				texture = T.Smoke,
				glow = 0,
				drag = 1,
				accel = dir * 3,
			}))
			VfxKit.flash(ctx.root, head, wind(ctx, 0.6), 0.9 * s, 0.25, ctx.reduce)
		end,
	},
}

-- The sky over the target's whole side: high over the middle of its row, and how wide the row is.
local function skyOver(ctx: Context): (Vector3, number)
	local sum, count = Vector3.zero, 0
	local low, high = ctx.to, ctx.to
	for _, id in LookKit.teamOf(ctx) do
		local at = ArenaView.aimPoint(ctx.view, id)
		if at then
			sum += at
			count += 1
			low = low:Min(at)
			high = high:Max(at)
		end
	end
	local middle = if count > 0 then sum / count else ctx.to
	return middle + UP * SKY_HEIGHT * ctx.stage, math.max((high - low).Magnitude + 6, 8)
end

-- A wheel of cloud turning in the sky at `sky`, `width` across: haze that boils, rings that wheel and streamlines that
-- chase round its rim. It gathers over `grow` and breaks up after `stay`.
local function cloudWheel(ctx: Context, sky: Vector3, width: number, grow: number, stay: number)
	local radius = width * 0.5
	local holder = VfxKit.part(ctx.root, CLOUD, Vector3.new(width, 1.2, width * 0.6), CFrame.new(sky))
	holder.Transparency = 1
	local cloud = particles(ctx, holder, CLOUD, {
		count = 0,
		speed = NumberRange.new(0.3, 1),
		size = 2.2,
		life = 1.8,
		texture = T.Smoke,
		glow = 0,
		drag = 1,
		spin = 40,
	})
	local billow = 2.6 * ctx.stage
	cloud.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, billow * 0.6),
		NumberSequenceKeypoint.new(0.4, billow),
		NumberSequenceKeypoint.new(1, billow * 1.15),
	})
	cloud.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.35),
		NumberSequenceKeypoint.new(0.7, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	cloud.Rate = ctx.count(math.ceil(width))
	cloud.Enabled = true
	task.delay(math.max(stay - 1, 0.2), function()
		cloud.Enabled = false
	end)
	retire({ holder }, stay + 2, false)
	local rings: { BasePart } = {}
	for k = 1, 3 do
		local ring =
			VfxKit.mesh(ctx.root, "Ring", 0.5 / RING_UNIT, if k == 2 then WHITE else wind(ctx, 0.3), CFrame.new(sky))
		ring.Transparency = 1
		rings[k] = ring
	end
	local total = stay + 0.6
	VfxKit.animate(ctx.root, total, function(alpha)
		local time = alpha * total
		local born = 1 - (1 - math.min(time / grow, 1)) ^ 2
		local gone = math.clamp((time - stay) / 0.6, 0, 1)
		for k, ring in rings do
			local r = radius * (0.35 + 0.25 * k) * (0.4 + 0.6 * born) * (1 + 0.3 * gone)
			ring.Size = RING * (r / RING_UNIT)
			local wobble = if ctx.reduce then 0 else time * (1.5 + k * 0.4)
			ring.CFrame = CFrame.new(sky + UP * (k - 2) * 0.5 * ctx.stage)
				* CFrame.Angles(math.sin(wobble) * 0.08, 0, math.cos(wobble) * 0.08)
			local base = 0.45 + 0.1 * k
			ring.Transparency = base + (1 - base) * math.max(1 - born, gone)
		end
	end)
	retire(rings, total + 0.05, false)
	local chasers = if ctx.reduce then 2 else 4
	for k = 1, chasers do
		orbit(ctx, function(): Vector3
			return sky + UP * (k % 2) * 0.4 * ctx.stage
		end, radius * (0.55 + 0.1 * k), if k % 2 == 0 then 0.9 else 0.7, stay, 0.14 * ctx.scale, WHITE, 0.45, k * 1.6)
	end
end

-- A funnel of wind on `at` (a dais top) reaching `height` up into the cloud: rings stacked up it, wide at the top and
-- round the target's body at the bottom, its middle snaking as it spins, streamlines spiralling up it and haze turning
-- inside. It reaches down out of the cloud over `grow`, holds `hold`, then draws back up over `lift`.
local function funnel(ctx: Context, at: Vector3, height: number, grow: number, hold: number, lift: number)
	local stage = ctx.stage
	local bottom, top = 0.7 * ctx.scale, 2.4 * ctx.scale
	local n = if ctx.reduce then 6 else 9
	local rings: { BasePart } = {}
	for k = 1, n do
		local color = if k % 3 == 0 then WHITE elseif k % 2 == 0 then ctx.color else wind(ctx, 0.4)
		local ring = VfxKit.mesh(ctx.root, "Ring", 1, color, CFrame.new(at))
		ring.Transparency = 1
		rings[k] = ring
	end
	local total = grow + hold + lift
	local seed = math.random() * 10
	local function profile(u: number): number
		return bottom + (top - bottom) * u ^ 1.6
	end
	local function sway(u: number, time: number): Vector3
		local phase = seed + time * 4 + u * 5
		return Vector3.new(math.cos(phase), 0, math.sin(phase)) * 0.5 * stage * math.sin(math.pi * u)
	end
	VfxKit.animate(ctx.root, total, function(alpha)
		local time = alpha * total
		local reach = 1 - (1 - math.min(time / grow, 1)) ^ 2
		local back = math.clamp((time - grow - hold) / lift, 0, 1)
		for k, ring in rings do
			local u = (k - 0.5) / n
			ring.Size = RING * (profile(u) / RING_UNIT)
			local wobble = if ctx.reduce then 0 else time * 9 + k
			ring.CFrame = CFrame.new(at + UP * height * u + sway(u, time))
				* CFrame.Angles(math.sin(wobble) * 0.12, 0, math.cos(wobble) * 0.12)
			local shown = u >= 1 - reach and u >= back
			ring.Transparency = if shown then 0.3 + 0.35 * u + 0.35 * back else 1
		end
	end)
	retire(rings, total + 0.05, false)
	-- Streamlines spiralling up it.
	local streams = if ctx.reduce then 2 else 5
	for i = 1, streams do
		local phase = i * math.pi * 2 / streams
		local wait = grow + (i - 1) * hold / streams * 0.8
		streak(ctx, function(u: number): Vector3
			local angle = phase + u * math.pi * 5
			local r = profile(u) * 0.9
			return at + Vector3.new(math.cos(angle) * r, height * u, math.sin(angle) * r) + sway(u, wait + u * 0.6)
		end, 0.6, 0.13 * ctx.scale, WHITE, 0.35, wait)
	end
	-- Haze turning inside it.
	local holder = VfxKit.part(
		ctx.root,
		CLOUD,
		Vector3.new(bottom * 2.2, height * 0.6, bottom * 2.2),
		CFrame.new(at + UP * height * 0.35)
	)
	holder.Transparency = 1
	local mist = haze(stream(ctx, holder, CLOUD, 18, {
		count = 0,
		speed = NumberRange.new(1, 2.5),
		size = 1.3,
		life = 0.9,
		texture = T.Smoke,
		glow = 0,
		spin = 220,
		accel = UP * 2,
		drag = 1,
	}))
	task.delay(grow + hold, function()
		mist.Enabled = false
	end)
	retire({ holder }, total + 1, false)
end

type Chip = { phase: number, lift: number, speed: number, seed: number }

-- Chips of stone and grit the cyclone tears off the dais: they whirl up round `at`, then are flung out.
local function torn(ctx: Context, at: Vector3, reach: number, height: number, seconds: number)
	local n = if ctx.reduce then 4 else 9
	local rng = Random.new()
	local pieces: { BasePart } = {}
	local chips: { Chip } = {}
	for i = 1, n do
		local piece: BasePart
		if i % 3 == 0 then
			piece = VfxKit.part(
				ctx.root,
				wind(ctx, 0.5),
				Vector3.one * 0.25 * ctx.stage,
				CFrame.new(at),
				Enum.PartType.Ball
			)
		else
			piece = VfxKit.mesh(
				ctx.root,
				"Shard",
				rng:NextNumber(0.6, 1) * ctx.stage,
				if i % 2 == 0 then STONE else DUST,
				CFrame.new(at)
			)
			piece.Material = Enum.Material.Slate
		end
		pieces[i] = piece
		chips[i] = {
			phase = rng:NextNumber(0, math.pi * 2),
			lift = rng:NextNumber(0.5, 1),
			speed = rng:NextNumber(5, 8),
			seed = rng:NextNumber(0, 10),
		}
	end
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local time = alpha * seconds
		local fling = math.clamp((alpha - 0.7) / 0.3, 0, 1)
		for i, piece in pieces do
			local c = chips[i]
			local angle = c.phase + time * c.speed
			local h = height * c.lift * (1 - (1 - math.min(alpha / 0.7, 1)) ^ 2)
			local r = reach * (0.5 + 0.5 * h / height) * (1 + 2.5 * fling)
			piece.CFrame = CFrame.new(at + Vector3.new(math.cos(angle) * r, h, math.sin(angle) * r))
				* CFrame.Angles(time * 6 + c.seed, time * 4, c.seed)
			piece.Transparency = fling
		end
	end)
	retire(pieces, seconds + 0.05, false)
end

-- Zephyr: Cyclone. Streamlines spiral up round the caster while the sky over the enemy row starts to turn: a wheel of
-- cloud and wind gathers there. A funnel reaches down out of it onto each enemy in turn and tears through them, stone
-- chips and grit whirling up round them and flung out, then draws back up into the cloud.
looks.Cyclone = {
	school = "Zephyr",
	life = 5.4,
	beats = {
		Rune = function(ctx)
			local _, draw = cast(ctx, 5)
			local sky, width = skyOver(ctx)
			local timing = EffectPlan.Timing
			local targets = #LookKit.teamOf(ctx)
			local stay = draw + targets * (timing.StrikeSeconds + timing.AfterImpact) + 1.4
			cloudWheel(ctx, sky, width, draw, stay)
			VfxKit.sound(ctx.root, "SfxWindBurst", sky, 0.5)
		end,
		Strike = function(ctx)
			local sky = skyOver(ctx)
			funnel(ctx, ctx.ground, math.max(sky.Y - ctx.ground.Y, 6), ctx.cue.duration, 1, 0.6)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local body = stature(ctx)
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 0.6)
			torn(ctx, ctx.ground + UP * 0.3, 1.5 * ctx.stage, body * 2.4, 1.3)
			whirl(
				ctx,
				ctx.ground + UP * 0.3,
				3,
				1.2 * ctx.stage,
				1.7 * ctx.stage,
				body * 1.8,
				2,
				0.55,
				0.13 * s,
				WHITE,
				0.3
			)
			dust(ctx, ctx.ground + UP * 0.3, 14)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6.5 * s, 0.45)
			VfxKit.flash(ctx.root, ctx.to, wind(ctx, 0.5), 0.9 * s, 0.22, ctx.reduce)
			pool(ctx, ctx.ground, DAIS_TOP, 1.5, { wind(ctx, 0.3), ctx.color, DUST }, 0.5)
			afterglow(ctx, ctx.to, ctx.color, 12, 1.4, 1.1, true)
			VfxKit.shake(0.18 * ctx.power, 0.35, ctx.reduce)
		end,
	},
}

-- Where the Sky Sovereign hangs: in the sky behind the target's dais, facing the caster; and how tall it stands.
local function sovereignFrame(ctx: Context): (CFrame, number)
	local ground = ArenaView.groundPoint(ctx.view, ctx.cue.toId) or (ctx.to - UP * 3)
	local away = flat(ctx.to - ctx.from, Vector3.zAxis)
	local base = ground + away * (DAIS_TOP + SOVEREIGN_BACK * ctx.stage) + UP * SOVEREIGN_LIFT * ctx.stage
	return CFrame.lookAt(base, base - away), SOVEREIGN_HEIGHT * ctx.stage
end

-- Its spear shoulder, the arm's length and the way the arm points as it draws the spear back to throw (its own frame).
local function sovereignArm(ctx: Context, height: number): (Vector3, number, Vector3)
	return Vector3.new(1.8 * ctx.stage, 0.66 * height, 0), 0.3 * height, Vector3.new(0.35, 0.9, 1.05).Unit
end

-- The spear hand, drawn back, in the world: where its spear leaves from.
local function sovereignHand(ctx: Context): Vector3
	local frame, height = sovereignFrame(ctx)
	local shoulder, reach, cocked = sovereignArm(ctx, height)
	return frame * (shoulder + cocked * reach)
end

type Piece = { part: BasePart, home: CFrame, clear: number }
type Feather = { part: BasePart, side: number, rise: number, length: number }

-- The Sky Sovereign: a towering figure of wind in the sky behind the target, its body a turquoise haze round a white
-- heart of storm light, slit eyes, a crown of turning vanes, great wings of long feathers, a whirlwind for legs rising
-- from a bank of cloud, one arm reaching for the target and the other raising a spear of wind. It gathers out of the
-- wind over `form`, draws the spear back and throws at `swing` (the Projectile beat flies the spear), stays until
-- `stay` and then blows apart upward.
local function sovereign(ctx: Context, form: number, swing: number, stay: number)
	local frame, H = sovereignFrame(ctx)
	local s = ctx.stage
	local spin = if ctx.reduce then 0.3 else 1
	local pieces: { Piece } = {}
	local all: { BasePart } = {}
	local function keep(part: BasePart): BasePart
		part.Transparency = 1
		table.insert(all, part)
		return part
	end
	local function add(part: BasePart, home: CFrame, clear: number): BasePart
		keep(part)
		table.insert(pieces, { part = part, home = home, clear = clear })
		return part
	end
	add(ellipsoid(ctx, ctx.color, Vector3.new(2.8 * s, 0.3 * H, 1.7 * s), frame), CFrame.new(0, 0.56 * H, 0), 0.45)
	local heart = add(
		ellipsoid(ctx, WHITE, Vector3.new(1.2 * s, 0.15 * H, 0.8 * s), frame),
		CFrame.new(0, 0.58 * H, -0.2 * s),
		0.25
	)
	LookKit.light(heart, ctx.color, 30, 2.5)
	add(ellipsoid(ctx, ctx.color, Vector3.new(1.5 * s, 1.9 * s, 1.4 * s), frame), CFrame.new(0, 0.8 * H, 0), 0.35)
	for _, side in { -1, 1 } do
		add(
			ellipsoid(ctx, WHITE, Vector3.new(0.4 * s, 0.13 * s, 0.1 * s), frame),
			CFrame.new(side * 0.34 * s, 0.81 * H, -0.68 * s) * CFrame.Angles(0, 0, side * 0.25),
			0
		)
		add(
			VfxKit.part(ctx.root, wind(ctx, 0.3), Vector3.one * 1.1 * s, frame, Enum.PartType.Ball),
			CFrame.new(side * 1.8 * s, 0.66 * H, 0),
			0.3
		)
	end
	-- A crown of white vanes turning over its head.
	local crown: { BasePart } = {}
	for k = 1, 5 do
		crown[k] = keep(VfxKit.mesh(ctx.root, "Shard", 1.1 * s / SHARD.Z, WHITE, frame))
	end
	-- Wings: five long feathers a side, fanned up and out from its back.
	local wings: { Feather } = {}
	for _, side in { -1, 1 } do
		for k = 1, 5 do
			local length = (0.3 + 0.045 * k) * H
			local part = keep(VfxKit.mesh(ctx.root, "Petal", 1, if k % 2 == 0 then WHITE else wind(ctx, 0.45), frame))
			part.Size = Vector3.new(0.3, 0.05, 1) * length
			table.insert(wings, { part = part, side = side, rise = math.rad(5 + 17 * (k - 1)), length = length })
		end
	end
	-- Arms of wind with white hands, and the spear.
	local arms: { BasePart } = {}
	local hands: { BasePart } = {}
	for k = 1, 2 do
		arms[k] =
			keep(VfxKit.part(ctx.root, ctx.color, Vector3.new(0.05, 0.8 * s, 0.8 * s), frame, Enum.PartType.Cylinder))
		hands[k] = keep(VfxKit.part(ctx.root, WHITE, Vector3.one * 0.75 * s, frame, Enum.PartType.Ball))
	end
	local spear = keep(VfxKit.mesh(ctx.root, "Lance", 0.42 * H / LANCE.Z, WHITE, frame))
	LookKit.light(spear, ctx.color, 14, 1.5)
	-- Its whirlwind: rings narrowing down to the bank of cloud it rises from.
	local tail: { BasePart } = {}
	local tailRings = if ctx.reduce then 4 else 6
	for k = 1, tailRings do
		tail[k] = keep(VfxKit.mesh(ctx.root, "Ring", 1, if k % 2 == 0 then WHITE else ctx.color, frame))
	end
	local bank = keep(VfxKit.part(ctx.root, CLOUD, Vector3.new(7 * s, 1.5, 5 * s), frame))
	local clouds = haze(stream(ctx, bank, CLOUD, 14, {
		count = 0,
		speed = NumberRange.new(0.5, 1.5),
		size = 2.2,
		life = 1.6,
		texture = T.Smoke,
		glow = 0,
		drag = 1,
		spin = 30,
	}))
	task.delay(stay, function()
		clouds.Enabled = false
	end)

	local target = frame:PointToObjectSpace(ctx.to)
	local shoulder, reach, cocked = sovereignArm(ctx, H)
	local raised = Vector3.new(0.35, 1, 0.3).Unit
	local other = Vector3.new(-1.8 * s, 0.66 * H, 0)
	local current = frame
	local total = stay + 0.8
	VfxKit.animate(ctx.root, total, function(alpha)
		local time = alpha * total
		local born = 1 - (1 - math.min(time / math.max(form, 0.01), 1)) ^ 3
		local gone = math.clamp((time - stay) / 0.8, 0, 1)
		local fade = math.max(1 - born, gone)
		local f = frame + UP * ((born - 1) * 0.2 * H + gone * 0.25 * H)
		current = f
		local function show(part: BasePart, clear: number)
			part.Transparency = clear + (1 - clear) * fade
		end
		for _, piece in pieces do
			piece.part.CFrame = f * piece.home
			show(piece.part, piece.clear)
		end
		local turn = time * 1.2 * spin
		for k, vane in crown do
			local angle = turn + k * math.pi * 2 / 5
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local p = Vector3.new(0, 0.8 * H + 1.1 * s, 0) + out * 0.7 * s
			vane.CFrame = f * CFrame.lookAt(p, p + (out * 0.45 + Vector3.yAxis).Unit)
			show(vane, 0.1)
		end
		local beat = math.sin(time * 2.4) * math.rad(7) * spin
		for _, w in wings do
			local root = Vector3.new(w.side * 1.1 * s, 0.68 * H, 0.7 * s)
			local rise = w.rise + beat
			local dir = Vector3.new(w.side * math.cos(rise), math.sin(rise), 0.35).Unit
			local mid = root + dir * w.length * 0.5
			w.part.CFrame = f * CFrame.lookAt(mid, mid + dir)
			show(w.part, 0.45)
		end
		-- The spear arm draws back just before the throw and whips forward at `swing`.
		local cock = math.clamp((time - (swing - 0.35)) / 0.35, 0, 1)
		local throw = math.clamp((time - swing) / 0.15, 0, 1)
		local aim = (target - shoulder).Unit
		local handDir = raised:Lerp(cocked, cock):Lerp(aim, throw).Unit
		local grip = shoulder + handDir * reach
		span(arms[1], f * shoulder, f * grip, 0.8 * s)
		hands[1].CFrame = f * CFrame.new(grip)
		show(arms[1], 0.35)
		show(hands[1], 0.1)
		if throw > 0 then
			spear.Transparency = 1
		else
			local toward = (target - grip).Unit
			spear.CFrame = f * CFrame.lookAt(grip + toward * 0.1 * H, grip + toward * H)
			show(spear, 0.05)
		end
		-- The other arm reaches for the target.
		local point = other + ((target - other).Unit * 0.8 + Vector3.new(-0.3, 0.1, 0)).Unit * reach * 0.9
		span(arms[2], f * other, f * point, 0.75 * s)
		hands[2].CFrame = f * CFrame.new(point)
		show(arms[2], 0.35)
		show(hands[2], 0.1)
		for k, ring in tail do
			local u = (k - 0.5) / #tail
			ring.Size = RING * ((0.45 + 1.5 * u) * s / RING_UNIT)
			local wobble = time * 6 * spin + k
			local sway = Vector3.new(math.cos(time * 2 + u * 3), 0, math.sin(time * 2 + u * 3)) * 0.35 * s * (1 - u)
			ring.CFrame = f
				* CFrame.new(Vector3.new(0, 0.42 * H * u, 0) + sway)
				* CFrame.Angles(math.sin(wobble) * 0.15, 0, math.cos(wobble) * 0.15)
			show(ring, 0.3 + 0.2 * (1 - u))
		end
		bank.CFrame = f
	end)
	retire(all, total + 0.1, false)
	-- Air spinning round its whirlwind.
	local spinners = if ctx.reduce then 2 else 3
	for k = 1, spinners do
		local u = k / (spinners + 1)
		orbit(ctx, function(): Vector3
			return current * Vector3.new(0, 0.42 * H * u, 0)
		end, (0.5 + 1.5 * u) * s, if k % 2 == 0 then -2 else 2.2, stay, 0.15 * ctx.scale, WHITE, 0.3, k * 2)
	end
	-- The wind gathers into it from all round as it forms.
	local heartAt = frame * Vector3.new(0, 0.58 * H, 0)
	local gathering = if ctx.reduce then 3 else 6
	for i = 1, gathering do
		local angle = i * math.pi * 2 / gathering
		local start = frame * Vector3.new(math.cos(angle) * 6 * s, (0.3 + (i % 3) * 0.15) * H, math.sin(angle) * 4 * s)
		streak(ctx, function(u: number): Vector3
			return start:Lerp(heartAt, u) + UP * math.sin(math.pi * u) * 1.5 * s
		end, math.max(form * 0.8, 0.15), 0.18 * ctx.scale, WHITE, 0.35, form * 0.1 * (i % 3))
	end
end

-- Zephyr: Sky Sovereign. Wind rises off the caster into the sky and a great wind elemental gathers out of it behind
-- the enemy (see `sovereign`); it draws back its spear of wind and hurls it, three streamlines drilling round it and
-- rings of pressed air shed behind; it drives into the enemy in a downburst that blasts out over the floor, a spiral of
-- wind bursting up, stone chips flung and feathers from its wings drifting down after.
looks.SkySovereign = {
	school = "Zephyr",
	life = 4.4,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 6)
			-- The Projectile beat throws its spear as the rune finishes (at once with reduce motion's quick rune).
			local swing = if (ctx.cue.drawSeconds or 0) > 0 then draw else EffectPlan.Timing.RuneQuickSeconds
			sovereign(ctx, math.min(draw, swing), swing, swing + SOVEREIGN_FLIGHT + 0.9)
			-- Wind rises off the caster and arcs over into it.
			local frame, height = sovereignFrame(ctx)
			local heartAt = frame * Vector3.new(0, 0.58 * height, 0)
			local high = at:Lerp(heartAt, 0.5) + UP * 8 * ctx.stage
			for k = 1, 2 do
				streak(ctx, function(u: number): Vector3
					return at:Lerp(high, u):Lerp(high:Lerp(heartAt, u), u)
						+ UP * math.sin(u * math.pi * 6 + k * math.pi) * 0.5 * ctx.stage
				end, draw * 0.7, 0.2 * ctx.scale, if k == 1 then WHITE else wind(ctx, 0.3), 0.4, k * 0.08)
			end
			VfxKit.sound(ctx.root, "SfxWindBurst", frame.Position, 0.45)
			VfxKit.shake(0.1, draw, ctx.reduce)
		end,
		Projectile = function(ctx)
			local s = ctx.scale
			local seconds = ctx.cue.duration
			local from = sovereignHand(ctx)
			local to = ctx.to
			local direction = (to - from).Unit
			local length = 0.42 * SOVEREIGN_HEIGHT * ctx.stage
			local start = CFrame.lookAt(from, to)
			local spear =
				VfxKit.mesh(ctx.root, "Lance", length / LANCE.Z, WHITE, start * CFrame.new(0, 0, length * 0.3))
			LookKit.tipTrail(spear, WHITE, 0.5 * ctx.stage, 0.3, ctx.color)
			LookKit.light(spear, ctx.color, 18, 2.5)
			local pieces: { BasePart } = { spear }
			local drills: { BasePart } = {}
			local radius = 0.9 * ctx.stage
			for i = 1, 3 do
				local angle = i * math.pi * 2 / 3
				local mote = VfxKit.part(
					ctx.root,
					WHITE,
					Vector3.one * 0.1,
					start * CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius, 0.4 * length)
				)
				mote.Transparency = 1
				VfxKit.trail(mote, wind(ctx, 0.3), 0.16 * s, 0.3, ctx.color)
				drills[i] = mote
				table.insert(pieces, mote)
			end
			local popped = 0
			VfxKit.animate(ctx.root, seconds, function(alpha)
				local p = from:Lerp(to, alpha ^ 1.5)
				local f = CFrame.lookAt(p, p + direction)
				spear.CFrame = f * CFrame.new(0, 0, length * 0.3)
				for i, mote in drills do
					local angle = i * math.pi * 2 / 3 + alpha * (if ctx.reduce then 8 else 26)
					mote.CFrame = f * CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius, 0.4 * length)
				end
				local due = math.floor(alpha * 6)
				while popped < due do
					popped += 1
					VfxKit.ring(ctx.root, f * CFrame.Angles(math.rad(90), 0, 0), wind(ctx, 0.4), 0.6 * s, 2.4 * s, 0.3)
				end
			end)
			task.delay(seconds, function()
				retire(pieces, 0.35)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local stage = ctx.stage
			local body = stature(ctx)
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 0.55)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 0.45)
			VfxKit.flash(ctx.root, ctx.to, wind(ctx, 0.6), 1.6 * s, 0.3, ctx.reduce)
			local blast =
				VfxKit.part(ctx.root, ctx.color, Vector3.one * 1.5 * s, CFrame.new(ctx.to), Enum.PartType.Ball)
			blast.Material = Enum.Material.ForceField
			VfxKit.tween(blast, 0.5, { Size = Vector3.one * 10 * s }, Enum.EasingStyle.Quart)
			VfxKit.tween(blast, 0.55, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			retire({ blast }, 0.6, false)
			VfxKit.ring(ctx.root, facing(ctx, ctx.to), WHITE, 0.8, 6 * s, 0.35)
			for k = 0, 2 do
				task.delay(k * 0.08, function()
					VfxKit.ring(
						ctx.root,
						CFrame.new(ctx.ground + UP * (0.2 + 0.1 * k)),
						if k == 1 then WHITE else ctx.color,
						1,
						(5 + 1.5 * k) * s,
						0.45
					)
				end)
			end
			-- A downburst: air drives down onto the dais and blasts out over the floor.
			local n = if ctx.reduce then 4 else 8
			for i = 1, n do
				local angle = i * math.pi * 2 / n + math.random() * 0.3
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local a = ctx.ground + UP * 9 * stage + out * 0.8 * stage
				local b = ctx.ground + UP * 0.4 + out * 1.2 * stage
				local c = ctx.ground + UP * 0.5 + out * 8 * stage
				streak(ctx, function(u: number): Vector3
					return a:Lerp(b, u):Lerp(b:Lerp(c, u), u)
				end, 0.35, 0.18 * s, WHITE, 0.35, i * 0.012)
			end
			-- A spiral of wind bursts up from them.
			whirl(
				ctx,
				ctx.ground + UP * 0.3,
				5,
				1.4 * stage,
				3.6 * stage,
				body * 3,
				1.4,
				0.7,
				0.16 * s,
				wind(ctx, 0.5),
				0.4
			)
			dust(ctx, ctx.ground + UP * 0.3, 20)
			local chips: { BasePart } = {}
			for i = 1, if ctx.reduce then 5 else 10 do
				local chip = VfxKit.mesh(
					ctx.root,
					"Shard",
					math.random(6, 10) / 10 * stage,
					if i % 2 == 0 then STONE else DUST,
					CFrame.new(ctx.ground + UP * 0.4)
				)
				chip.Material = Enum.Material.Slate
				chips[i] = chip
			end
			scatter(ctx.ground + UP * 0.4, chips, 6.5 * stage, 0.8)
			retire(chips, 0.85, false)
			-- Feathers loosed from its wings drift down after.
			task.delay(0.25, function()
				feathers(ctx, ctx.to + UP * 5 * stage, 6, 4 * stage, 2.2)
			end)
			pool(ctx, ctx.ground, DAIS_TOP, 2.2, { WHITE, ctx.color, DUST }, 0.3)
			afterglow(ctx, ctx.to, ctx.color, 18, 2.6, 1.3, true)
			VfxKit.shake(0.55, 0.5, ctx.reduce)
		end,
	},
}

return table.freeze(looks)
