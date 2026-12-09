--!strict
-- Tempest's signature looks (A: VFX overhaul; batch 3). Owner: A.
-- Tempest is lightning that strikes and jumps: jagged bolts that fork and are gone in an instant, arcs that leap from
-- the caster and skitter over the ground, thunderheads that boil overhead with lightning flickering inside, a light
-- that stutters on and off as it dies (fire flickers and ice holds still; a storm strobes), a fern of branching lines
-- burnt into the dais where a bolt hit, and a violet haze of ozone that hangs after it. A status that lands after a
-- beat (the hex's weakness, the stun, the mark's brackets, the charge's motes) keeps its own look (StatusVisuals) and
-- plays right after these beats, so a look shows the spell, not the status.

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaView = require("./ArenaView")
local LookKit = require("./LookKit")
local VfxKit = require("./VfxKit")

type Context = LookKit.Context
type Look = LookKit.Look

local WHITE, UP = LookKit.WHITE, LookKit.UP
local T = VfxKit.Textures
local burst, particles, hand, retire, haze, hit, facing, climb, scatter =
	LookKit.burst,
	LookKit.particles,
	LookKit.hand,
	LookKit.retire,
	LookKit.haze,
	LookKit.hit,
	LookKit.facing,
	LookKit.climb,
	LookKit.scatter
local DAIS_TOP = LookKit.DAIS_TOP
local THUNDER = Color3.fromRGB(62, 54, 92) -- a thunderhead
local SCORCH = Color3.fromRGB(36, 26, 54) -- where a bolt's fern cools to
local OZONE = Color3.fromRGB(196, 178, 240) -- the haze after a strike
local CLOUD_HEIGHT = 10 -- a storm hangs this far above the aim points: in view of the battle camera

local looks: { [string]: Look } = {}

-- The school's glow paled toward white: a bolt's core.
local function hot(ctx: Context, k: number): Color3
	return ctx.glow:Lerp(WHITE, k)
end

-- How tall the target stands above its dais (its aim height).
local function stature(ctx: Context): number
	return math.max(ctx.to.Y - ctx.ground.Y, 2)
end

-- A bolt of lightning from `a` to `b`, gone once it fades so it doesn't hold its share of the part budget for the rest
-- of the look. It wanders `jag` studs off the line (by default in proportion to its length). Returns its corners.
local function arc(
	ctx: Context,
	a: Vector3,
	b: Vector3,
	width: number,
	forks: number,
	seconds: number,
	color: Color3?,
	jag: number?
): { Vector3 }
	local holder = Instance.new("Model")
	holder.Name = "Arc"
	holder.Parent = ctx.root
	-- Leaned toward the school color: the bolt's core whitens it anyway, and a pale halo blows out to white.
	local points = VfxKit.bolt(holder, a, b, (color or ctx.glow):Lerp(ctx.color, 0.5), {
		width = width,
		jag = jag or math.min((b - a).Magnitude * 0.14, 2.4 * ctx.stage),
		forks = forks,
		seconds = seconds,
		reduce = ctx.reduce,
	})
	task.delay(seconds + 0.05, function()
		holder:Destroy()
	end)
	return points
end

-- The same channel lit again: lightning restrikes down the path it burnt, a white core along `points`.
local function restrike(ctx: Context, points: { Vector3 }, width: number, seconds: number)
	local pieces: { BasePart } = {}
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local piece = VfxKit.part(
			ctx.root,
			hot(ctx, 0.75),
			Vector3.new(width, width, (b - a).Magnitude + width),
			CFrame.lookAt((a + b) / 2, b)
		)
		VfxKit.tween(piece, seconds, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		table.insert(pieces, piece)
	end
	retire(pieces, seconds + 0.05, false)
end

-- Lightning's light: it stutters on and off as it dies away (steady with reduce motion).
local function strobe(ctx: Context, at: Vector3, range: number, brightness: number, seconds: number)
	local holder = VfxKit.part(ctx.root, ctx.glow, Vector3.one * 0.2, CFrame.new(at))
	holder.Transparency = 1
	local light = LookKit.light(holder, ctx.glow, range, brightness)
	local on, blink = true, 0
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local fade = (1 - alpha) ^ 1.6
		if not ctx.reduce and alpha * seconds >= blink then
			on = math.random() < 0.6
			blink = alpha * seconds + 0.03 + math.random() * 0.07
		end
		light.Brightness = brightness * fade * (if on or ctx.reduce then 1 else 0.12)
	end)
	retire({ holder }, seconds + 0.05, false)
end

-- Where lightning hit, burnt into the dais at `at`: a fern of branching lines that glows white-hot, cools to violet,
-- then to char, and fades.
local function scorch(ctx: Context, at: Vector3, radius: number, seconds: number)
	local r = math.min(radius, DAIS_TOP - 0.1)
	local w = math.max(0.15 * ctx.scale, 0.2) -- seen in Studio: thinner, the fern was a scratch from the battle camera
	local floor = at + UP * 0.08
	local rng = Random.new()
	local lines: { BasePart } = {}
	local function line(a: Vector3, b: Vector3, width: number)
		local piece = VfxKit.part(
			ctx.root,
			hot(ctx, 0.6),
			Vector3.new(width, 0.04, (b - a).Magnitude + width),
			CFrame.lookAt((a + b) / 2, b)
		)
		table.insert(lines, piece)
	end
	local branches = if ctx.reduce then 4 else 6
	local spin = rng:NextNumber(0, math.pi)
	for i = 1, branches do
		local angle = spin + i * math.pi * 2 / branches + rng:NextNumber(-0.25, 0.25)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local side = Vector3.new(-out.Z, 0, out.X)
		local knee = floor + out * r * 0.45 + side * rng:NextNumber(-0.1, 0.1) * r
		local tip = floor + out * r * rng:NextNumber(0.8, 1) + side * rng:NextNumber(-0.12, 0.12) * r
		line(floor, knee, w)
		line(knee, tip, w * 0.7)
		line(knee, knee + (out + side * (if i % 2 == 0 then 1 else -1)).Unit * r * 0.35, w * 0.5)
	end
	for _, piece in lines do
		VfxKit.tween(piece, seconds * 0.3, { Color = ctx.color })
	end
	task.delay(seconds * 0.3, function()
		for _, piece in lines do
			VfxKit.tween(piece, seconds * 0.7, { Color = SCORCH, Transparency = 1 })
		end
	end)
	retire(lines, seconds + 0.05, false)
end

-- Arcs that skitter out over the ground from `at`, in `bursts` over `seconds`: the charge left behind.
local function crawl(ctx: Context, at: Vector3, reach: number, bursts: number, seconds: number)
	local count = if ctx.reduce then 1 else bursts
	for b = 0, count - 1 do
		task.delay(seconds * b / count, function()
			for _ = 1, 2 do
				local angle = math.random() * math.pi * 2
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local from = at + UP * 0.15 + out * reach * math.random() * 0.3
				local to = at + UP * 0.15 + out * reach * (0.7 + math.random() * 0.3)
				arc(ctx, from, to, 0.06 * ctx.scale, 0, 0.18)
			end
		end)
	end
end

-- What hangs after a strike: a faint violet haze with sparks drifting in it.
local function ozone(ctx: Context, at: Vector3, count: number)
	haze(burst(ctx, CFrame.new(at), OZONE, {
		count = ctx.count(count),
		speed = NumberRange.new(0.5, 1.5),
		size = 1.4,
		life = 1.6,
		texture = T.Smoke,
		glow = 0.3,
		drag = 1,
	}))
	burst(ctx, CFrame.new(at), WHITE, {
		count = ctx.count(count),
		speed = NumberRange.new(1, 3),
		size = 0.14,
		life = 1.2,
		drag = 2,
		fade = ctx.glow,
		accel = -UP * 0.5,
	})
end

-- Sparks flung out from a hit, falling.
local function sparks(ctx: Context, at: Vector3, count: number, speed: number)
	burst(ctx, CFrame.new(at), hot(ctx, 0.5), {
		count = ctx.count(count),
		speed = NumberRange.new(speed * 0.5, speed),
		size = 0.22,
		life = 0.5,
		drag = 3,
		accel = -UP * 14,
		fade = ctx.color,
	})
end

-- A thunderhead at `frame`, `width` studs across: dark cloud that boils for `seconds` with lightning flickering inside
-- it. Its puffs swell and hold (seen in Studio with Hailstorm: a sparks-style cloud was a few faint wisps).
local function thunderhead(ctx: Context, frame: CFrame, width: number, seconds: number): BasePart
	local holder = VfxKit.part(ctx.root, THUNDER, Vector3.new(width, 1.5, math.max(width * 0.4, 5)), frame)
	holder.Transparency = 1
	local cloud = particles(ctx, holder, THUNDER, {
		count = 0,
		speed = NumberRange.new(0.3, 1),
		size = 2.4,
		life = 1.8,
		texture = T.Smoke,
		glow = 0,
		drag = 1,
	})
	local puff = 2.4 * ctx.stage * 1.3
	cloud.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, puff * 0.6),
		NumberSequenceKeypoint.new(0.4, puff),
		NumberSequenceKeypoint.new(1, puff * 1.15),
	})
	cloud.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	cloud.Rate = ctx.count(math.ceil(width * 1.2))
	if holder.Parent then
		cloud:Emit(ctx.count(math.ceil(width * 0.8)))
	end
	cloud.Enabled = true
	task.delay(math.max(seconds - 1.2, 0.2), function()
		cloud.Enabled = false
	end)
	-- Lightning flickering inside: short arcs across the cloud's belly, lighting it from within.
	local flickers = if ctx.reduce then 1 else math.max(2, math.floor(seconds * 2.5))
	for i = 1, flickers do
		task.delay(seconds * 0.8 * (i - 0.5) / flickers, function()
			local a = frame * Vector3.new((math.random() - 0.5) * width * 0.8, -0.5, (math.random() - 0.5) * 2)
			local b = a + frame.RightVector * (math.random() - 0.5) * width * 0.5 - UP * math.random()
			arc(ctx, a, b, 0.08 * ctx.stage, 1, 0.15, hot(ctx, 0.3))
		end)
	end
	strobe(ctx, frame.Position - UP, 36, 2.2, seconds)
	return holder
end

-- A storm over the target's whole side, as wide as the row, turned to face the caster.
local function stormOver(ctx: Context): (CFrame, number)
	local sum, count = Vector3.zero, 0
	local low, high = ctx.to, ctx.to
	for _, id in LookKit.teamOf(ctx) do
		local at = ArenaView.aimPoint(ctx.view, id)
		if at then
			sum += at
			count += 1
			low = Vector3.new(math.min(low.X, at.X), math.min(low.Y, at.Y), math.min(low.Z, at.Z))
			high = Vector3.new(math.max(high.X, at.X), math.max(high.Y, at.Y), math.max(high.Z, at.Z))
		end
	end
	local sky = (if count > 0 then sum / count else ctx.to) + UP * CLOUD_HEIGHT
	local toward = Vector3.new(ctx.from.X - sky.X, 0, ctx.from.Z - sky.Z)
	local frame = if toward.Magnitude > 1e-3 then CFrame.lookAt(sky, sky + toward) else CFrame.new(sky)
	return frame, math.max((high - low).Magnitude + 8, 10)
end

-- Across the screen at `at`: the camera's right, flat (a dive or a clap that crosses the view reads from any seat).
local function across(ctx: Context, at: Vector3): Vector3
	local right = CFrame.lookAt(LookKit.eye(ctx), at).RightVector
	local flat = Vector3.new(right.X, 0, right.Z)
	return if flat.Magnitude > 1e-3 then flat.Unit else Vector3.xAxis
end

-- Which side a target's dive or hop comes from: alternate along the row, so strikes on a team don't all look alike.
local function sideOf(ctx: Context): number
	local id = ctx.cue.toId or ""
	return if (string.byte(id, -1) or 0) % 2 == 0 then -1 else 1
end

-- The cast every Tempest spell shares: sparks snap into the hand from all round, arcs climb the caster from their
-- dais, a ring of charge spreads under them, and the hand flashes as the rune finishes.
local function charge(ctx: Context, snaps: number): (Vector3, number, CFrame)
	local at, frame = hand(ctx)
	local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
	local count = if ctx.reduce then 1 else snaps
	for i = 0, count - 1 do
		task.delay(draw * i / count, function()
			local a = at + Random.new():NextUnitVector() * 1.8 * ctx.scale
			arc(ctx, a, at, 0.07 * ctx.scale, 0, 0.16, hot(ctx, 0.3))
		end)
	end
	for i = 1, if ctx.reduce then 1 else 2 do
		task.delay(draw * (0.25 + 0.3 * i), function()
			local angle = math.random() * math.pi * 2
			local foot = ctx.ground + UP * 0.2 + Vector3.new(math.cos(angle), 0, math.sin(angle)) * DAIS_TOP * 0.8
			arc(ctx, foot, at, 0.08 * ctx.scale, 1, 0.2)
		end)
	end
	VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, ctx.scale, 3.2 * ctx.scale, draw + 0.2)
	task.delay(draw, function()
		VfxKit.flash(ctx.root, at, hot(ctx, 0.3), 1.3 * ctx.scale, 0.25, ctx.reduce)
		sparks(ctx, at, 12, 9)
	end)
	return at, draw, frame
end

-- Tempest: Static Strike. Sparks snap into the hand; a thunderhead boils up over the target with a sigil spinning
-- under it and leaders feeling their way down; the bolt strikes three times down one channel, arcs skitter over the
-- ground and a fern is burnt into the dais under a haze of ozone.
local SIGIL_HEIGHT = 13

looks.StaticStrike = {
	school = "Tempest",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			charge(ctx, 4)
		end,
		Strike = function(ctx)
			local seconds = ctx.cue.duration
			local sky = ctx.to + UP * SIGIL_HEIGHT
			thunderhead(ctx, CFrame.new(sky + UP * 1.5), 9 * ctx.stage * 0.6, seconds + 1.6)
			local outer =
				VfxKit.ring(ctx.root, CFrame.new(sky), ctx.color, 5.5 * ctx.scale, 3.5 * ctx.scale, seconds + 0.4)
			local inner = VfxKit.ring(ctx.root, CFrame.new(sky), ctx.glow, 1, 2.2 * ctx.scale, seconds + 0.4)
			VfxKit.animate(ctx.root, seconds + 0.3, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 6
				outer.CFrame = CFrame.new(sky) * CFrame.Angles(0, spin, 0)
				inner.CFrame = CFrame.new(sky) * CFrame.Angles(0, -spin * 1.5, 0)
			end)
			-- Leaders feel their way down in steps, and a streamer reaches up from the target to meet them.
			arc(ctx, sky, sky:Lerp(ctx.to, 0.35), 0.07 * ctx.scale, 1, 0.14)
			if not ctx.reduce then
				task.delay(seconds * 0.5, function()
					arc(ctx, sky:Lerp(ctx.to, 0.3), sky:Lerp(ctx.to, 0.62), 0.07 * ctx.scale, 1, 0.14)
					arc(ctx, ctx.to, ctx.to + UP * 1.6 * ctx.stage, 0.05 * ctx.scale, 0, 0.12)
				end)
			end
			VfxKit.flash(ctx.root, sky, ctx.glow, 1.6 * ctx.scale, seconds + 0.2, ctx.reduce)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local sky = ctx.to + UP * SIGIL_HEIGHT
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to)
			local channel = arc(
				ctx,
				sky,
				ctx.ground + UP * 0.3,
				0.28 * s,
				2 + math.floor(ctx.power),
				0.45,
				ctx.glow,
				1.6 * ctx.stage
			)
			if not ctx.reduce then
				task.delay(0.09, function()
					restrike(ctx, channel, 0.2 * s, 0.12)
				end)
				task.delay(0.2, function()
					restrike(ctx, channel, 0.14 * s, 0.1)
				end)
			end
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.5), 2.8 * s, 0.3, ctx.reduce)
			local floor = CFrame.new(ctx.ground + UP * 0.25)
			VfxKit.ring(ctx.root, floor, ctx.glow, 1, 8 * s, 0.3)
			task.delay(0.08, function()
				VfxKit.ring(ctx.root, floor, ctx.color, 0.8, 5.5 * s, 0.35)
			end)
			crawl(ctx, ctx.ground, DAIS_TOP * 1.6, 4, 1.2)
			scorch(ctx, ctx.ground, DAIS_TOP, 2.2)
			sparks(ctx, ctx.to, math.floor(24 * ctx.power), 22)
			ozone(ctx, ctx.to, 8)
			strobe(ctx, ctx.to, 26, 4, 0.9)
			VfxKit.shake(0.3 * ctx.power, 0.35, ctx.reduce)
		end,
	},
}

-- A ball of lightning: a white-hot core in a glowing violet shell, lighting what it passes.
local function orb(ctx: Context, at: Vector3, size: number): (BasePart, BasePart, PointLight)
	local core = VfxKit.part(ctx.root, hot(ctx, 0.7), Vector3.one * size * 0.5, CFrame.new(at), Enum.PartType.Ball)
	-- A see-through glowing shell (seen in Studio: a ForceField shell didn't show and the core was a dot).
	local shell = VfxKit.part(ctx.root, ctx.color, Vector3.one * size, CFrame.new(at), Enum.PartType.Ball)
	shell.Transparency = 0.5
	return core, shell, LookKit.light(core, ctx.glow, 14, 3)
end

-- Tempest: Ball Lightning. A crackling orb swells in the hand and drifts across, wobbling, throwing arcs at the
-- floor; it bursts against the target into arcs flung every way.
looks.BallLightning = {
	school = "Tempest",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			local at, draw = charge(ctx, 3)
			local core, shell = orb(ctx, at, 0.2 * ctx.scale)
			VfxKit.tween(core, draw, { Size = Vector3.one * 0.6 * ctx.scale })
			VfxKit.tween(shell, draw, { Size = Vector3.one * 1.2 * ctx.scale })
			if not ctx.reduce then
				for i = 1, 3 do
					task.delay(draw * (0.2 + 0.25 * i), function()
						local r = 0.5 * ctx.scale * (0.5 + 0.2 * i)
						local d = Random.new():NextUnitVector()
						arc(
							ctx,
							at + d * r,
							at - d * r + Random.new():NextUnitVector() * r * 0.4,
							0.05 * ctx.scale,
							0,
							0.12
						)
					end)
				end
			end
			retire({ core, shell }, draw + 0.02, false)
			task.delay(draw, function()
				core.Transparency, shell.Transparency = 1, 1
			end)
		end,
		Projectile = function(ctx)
			local seconds = ctx.cue.duration
			local from = hand(ctx)
			local to = ctx.to
			local direction = to - from
			local side = direction:Cross(UP)
			side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
			local size = ctx.scale * math.clamp(ctx.cue.scale, 0.8, 1.2)
			local core, shell, light = orb(ctx, from, 1.6 * size)
			VfxKit.trail(core, ctx.glow, 0.5 * size, 0.2, ctx.color)
			local seed = math.random() * 10
			local last = from
			VfxKit.animate(ctx.root, seconds, function(alpha)
				-- It drifts rather than flies: easing in and out, wobbling side to side and bobbing.
				local a = alpha * alpha * (3 - 2 * alpha)
				local wobble = if ctx.reduce
					then 0
					else math.sin(alpha * math.pi * 4 + seed) * math.sin(math.pi * alpha)
				local at = from:Lerp(to, a)
					+ side * wobble * 0.9 * ctx.stage
					+ UP * math.sin(math.pi * a) * 1.6 * ctx.stage
				core.CFrame, shell.CFrame = CFrame.new(at), CFrame.new(at)
				local pulse = if ctx.reduce then 1 else 0.9 + 0.2 * math.noise(seed, alpha * 12)
				shell.Size = Vector3.one * 1.6 * size * pulse
				light.Brightness = 3 * pulse
				last = at
			end)
			-- Arcs it throws at the floor and the air as it goes.
			local throws = if ctx.reduce then 0 else 5
			for i = 1, throws do
				task.delay(seconds * (i - 0.5) / throws, function()
					local reach = Random.new():NextUnitVector() * 2.4 * ctx.stage
					local below = last - UP * (1.5 + math.random() * 2) * ctx.stage
					arc(ctx, last, if i % 2 == 0 then below else last + reach, 0.06 * ctx.scale, 0, 0.12)
				end)
			end
			task.delay(seconds, function()
				retire({ core, shell }, 0.25)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 1.2)
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.5), 2.4 * s, 0.3, ctx.reduce)
			VfxKit.ring(ctx.root, facing(ctx, ctx.to), ctx.glow, 0.5 * s, 4 * s, 0.3)
			local rng = Random.new()
			for _ = 1, if ctx.reduce then 3 else 6 do
				local out = rng:NextUnitVector()
				out = Vector3.new(out.X, math.abs(out.Y) * 0.6 - 0.1, out.Z).Unit
				arc(ctx, ctx.to, ctx.to + out * 3.2 * s, 0.08 * s, 1, 0.25)
			end
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.color, 1, 5 * s, 0.35)
			crawl(ctx, ctx.ground, DAIS_TOP * 1.3, 3, 0.8)
			scorch(ctx, ctx.ground, DAIS_TOP * 0.8, 1.8)
			sparks(ctx, ctx.to, math.floor(20 * ctx.power), 18)
			ozone(ctx, ctx.to, 6)
			strobe(ctx, ctx.to, 20, 3, 0.7)
			VfxKit.shake(0.2 * ctx.power, 0.25, ctx.reduce)
		end,
	},
}

-- Rings spun round `at` on tumbling axes, flickering: a cage of static.
local function cage(ctx: Context, at: Vector3, count: number, radius: number, color: Color3): { BasePart }
	local unit = VfxKit.MeshSizes.Ring.X / 2
	local rings: { BasePart } = {}
	for i = 1, count do
		local ring =
			VfxKit.mesh(ctx.root, "Ring", radius / unit, if i % 2 == 0 then ctx.color else color, CFrame.new(at))
		ring.Size *= Vector3.new(1, 3, 1)
		rings[i] = ring
	end
	return rings
end

local function tumble(ctx: Context, rings: { BasePart }, at: Vector3, clock: number)
	for i, ring in rings do
		local turn = if ctx.reduce then 0.4 else clock * (5 + i * 2)
		ring.CFrame = CFrame.new(at) * CFrame.Angles(turn + i * 1.1, turn * 0.7 + i * 2, i * 0.6)
		if not ctx.reduce then
			ring.Transparency = if math.random() < 0.25 then 0.7 else 0.05
		end
	end
end

-- Tempest: Static Hex. Static crackles over the fingers and a jagged hex sign is scratched in the air; a knot of
-- static in a tumbling cage zigzags over and clings to the target, crackling round them (the weakness's disc slams
-- down after it).
looks.StaticHex = {
	school = "Tempest",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw, frame = charge(ctx, 3)
			-- The hex: a hexagon of short arcs drawn edge by edge in front of the hand, then gone into it.
			local front = at + frame.LookVector * 1.2 * ctx.scale
			local r = 1.1 * ctx.scale
			local corners = {}
			for i = 0, 5 do
				local angle = i * math.pi / 3 + math.pi / 6
				corners[i + 1] = front + (frame.RightVector * math.cos(angle) + frame.UpVector * math.sin(angle)) * r
			end
			local edges = if ctx.reduce then 0 else 6
			for i = 1, edges do
				task.delay(draw * 0.7 * (i - 1) / edges, function()
					arc(
						ctx,
						corners[i],
						corners[i % 6 + 1],
						0.06 * ctx.scale,
						0,
						draw * 0.7 - draw * 0.7 * (i - 1) / edges + 0.1,
						hot(ctx, 0.2),
						0.15 * ctx.scale
					)
				end)
			end
			VfxKit.ring(
				ctx.root,
				CFrame.lookAt(front, front + frame.LookVector) * CFrame.Angles(math.rad(90), 0, 0),
				ctx.color,
				r * 1.2,
				r * 0.3,
				draw + 0.1
			)
		end,
		Projectile = function(ctx)
			local seconds = ctx.cue.duration
			local from = hand(ctx)
			local to = ctx.to
			local direction = to - from
			local side = direction:Cross(UP)
			side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
			local s = ctx.stage
			-- It zigzags like the lightning it is, not a smooth arc.
			local zig = {
				from,
				from + direction * 0.25 + side * 0.8 * s + UP * 0.6 * s,
				from + direction * 0.5 - side * 0.8 * s + UP * 0.9 * s,
				from + direction * 0.75 + side * 0.6 * s + UP * 0.5 * s,
				to,
			}
			local function path(u: number): Vector3
				local x = math.clamp(u, 0, 1) * 4
				local i = math.clamp(math.floor(x), 0, 3)
				return zig[i + 1]:Lerp(zig[i + 2], x - i)
			end
			local knot = VfxKit.part(
				ctx.root,
				hot(ctx, 0.3),
				Vector3.one * 0.7 * ctx.scale,
				CFrame.new(from),
				Enum.PartType.Ball
			)
			VfxKit.trail(knot, ctx.color, 0.6 * ctx.scale, 0.22, ctx.glow)
			local light = LookKit.light(knot, ctx.glow, 10, 2)
			local rings = cage(ctx, from, 3, 1 * ctx.scale, ctx.glow)
			VfxKit.animate(ctx.root, seconds, function(alpha)
				local at = path(alpha)
				knot.CFrame = CFrame.new(at)
				tumble(ctx, rings, at, alpha * seconds)
				light.Brightness = if ctx.reduce or math.random() < 0.7 then 2 else 0.4
			end)
			task.delay(seconds, function()
				retire({ knot }, 0.2)
				retire(rings, 0.05)
				-- It clings: the cage closes round the target's body and crackles there, sparks dribbling off it.
				local h = stature(ctx)
				local body = ctx.to - UP * h * 0.25
				local hold = cage(ctx, body, 3, h * 0.75, ctx.glow)
				local start = os.clock()
				VfxKit.animate(ctx.root, 1.3, function(alpha)
					local r = if alpha < 0.2 then 1.4 - alpha * 2 else 1
					for _, ring in hold do
						ring.Size = VfxKit.MeshSizes.Ring
							* (h * 0.75 * r / (VfxKit.MeshSizes.Ring.X / 2))
							* Vector3.new(1, 3, 1)
					end
					tumble(ctx, hold, body, (os.clock() - start) * 0.6)
					if alpha > 0.75 then
						for _, ring in hold do
							ring.Transparency = math.max(ring.Transparency, (alpha - 0.75) / 0.25)
						end
					end
				end)
				retire(hold, 1.35, false)
				for i = 1, if ctx.reduce then 1 else 4 do
					task.delay(0.25 * (i - 1), function()
						local a = body + Random.new():NextUnitVector() * h * 0.7
						local b = body + Random.new():NextUnitVector() * h * 0.7
						arc(ctx, a, b, 0.05 * ctx.scale, 0, 0.14)
					end)
				end
				burst(ctx, CFrame.new(body), hot(ctx, 0.4), {
					count = ctx.count(16),
					speed = NumberRange.new(1, 3),
					size = 0.16,
					life = 0.9,
					accel = -UP * 6,
					fade = ctx.color,
				})
				haze(burst(ctx, CFrame.new(body), ctx.color, {
					count = ctx.count(6),
					speed = NumberRange.new(0.3, 1),
					size = 1.4,
					life = 1.2,
					texture = T.Smoke,
					glow = 0.4,
					drag = 1,
				}))
				VfxKit.sound(ctx.root, "SfxStaticCast", body, 1.4)
			end)
		end,
		-- Only for the hex's enemy copy (Hollow Curse), which also hits: a pop of static.
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 1.3)
			VfxKit.flash(ctx.root, ctx.to, ctx.glow, 2 * s, 0.25, ctx.reduce)
			for _ = 1, if ctx.reduce then 2 else 4 do
				arc(ctx, ctx.to, ctx.to + Random.new():NextUnitVector() * 2.6 * s, 0.06 * s, 1, 0.22)
			end
			crawl(ctx, ctx.ground, DAIS_TOP * 1.2, 2, 0.6)
			sparks(ctx, ctx.to, 14, 14)
			strobe(ctx, ctx.to, 16, 2.5, 0.6)
			VfxKit.shake(0.15 * ctx.power, 0.2, ctx.reduce)
		end,
	},
}

-- A lance of lightning, point down, above `at`.
local LANCE_HEIGHT = 9

local function lanceDown(ctx: Context, at: Vector3, size: number): BasePart
	return VfxKit.mesh(ctx.root, "Lance", size, hot(ctx, 0.5), CFrame.new(at) * CFrame.Angles(-math.pi / 2, 0, 0))
end

-- Tempest: Spellbreaker. A lance of lightning forms over the hand; flung, it cracks whatever wards the target and
-- the ward bursts into shards; then it hangs over the target point down and drives into the dais, splitting it in a
-- cross of arcs.
looks.Spellbreaker = {
	school = "Tempest",
	life = 2.8,
	beats = {
		Rune = function(ctx)
			local at, draw, frame = charge(ctx, 4)
			local over = at + frame.UpVector * 1.2 * ctx.scale
			local lance = VfxKit.mesh(ctx.root, "Lance", 0.15 * ctx.scale, hot(ctx, 0.5), CFrame.lookAt(over, ctx.to))
			lance.Transparency = 0.5
			VfxKit.tween(lance, draw, {
				Size = VfxKit.MeshSizes.Lance * 0.42 * ctx.scale,
				Transparency = 0,
			})
			for i = 1, if ctx.reduce then 0 else 2 do
				task.delay(draw * 0.4 * i, function()
					local tip = over + (ctx.to - over).Unit * 0.9 * ctx.scale
					arc(ctx, over - (ctx.to - over).Unit * 0.9 * ctx.scale, tip, 0.05 * ctx.scale, 1, 0.15)
				end)
			end
			retire({ lance }, draw + 0.02, false)
			task.delay(draw, function()
				lance.Transparency = 1
			end)
		end,
		-- The ward breaks (the Dispelled cue, when there is one): flung, the lance cracks the target's ward, cracks
		-- race over it and it bursts into shards.
		Status = function(ctx)
			local h = stature(ctx)
			local middle = ctx.to - UP * h * 0.25
			local radius = h * 0.75 + 0.6 * ctx.stage
			local from = if ctx.cue.fromId and ctx.cue.fromId ~= ctx.cue.toId then hand(ctx) else middle + UP * 8
			local toward = (from - middle).Unit
			local struck = middle + toward * radius
			local fly = 0.12
			local lance = VfxKit.mesh(ctx.root, "Lance", 0.42 * ctx.scale, hot(ctx, 0.5), CFrame.lookAt(from, struck))
			LookKit.tipTrail(lance, ctx.glow, 0.4 * ctx.scale, 0.15, ctx.color)
			VfxKit.tween(
				lance,
				fly,
				{ CFrame = CFrame.lookAt(struck, struck + (struck - from).Unit) },
				Enum.EasingStyle.Linear
			)
			task.delay(fly, function()
				retire({ lance }, 0.2)
				VfxKit.sound(ctx.root, "SfxFrostShatter", struck, 1.3)
				local shell =
					VfxKit.part(ctx.root, ctx.glow, Vector3.one * radius * 2, CFrame.new(middle), Enum.PartType.Ball)
				shell.Transparency = 0.6
				VfxKit.flash(ctx.root, struck, hot(ctx, 0.6), 1.2 * ctx.scale, 0.2, ctx.reduce)
				-- Cracks race over the ward from where it was struck.
				local rng = Random.new()
				for _ = 1, if ctx.reduce then 2 else 4 do
					local d = rng:NextUnitVector()
					local far = middle + (d - toward * 0.6).Unit * radius
					arc(ctx, struck, far, 0.06 * ctx.scale, 1, 0.22, hot(ctx, 0.4), 0.3 * ctx.scale)
				end
				task.delay(0.2, function()
					shell.Transparency = 1
					local shards: { BasePart } = {}
					for i = 1, if ctx.reduce then 5 else 9 do
						local d = rng:NextUnitVector()
						shards[i] = VfxKit.mesh(
							ctx.root,
							"Shard",
							(0.7 + (i % 3) * 0.25) * ctx.scale,
							if i % 2 == 0 then ctx.color else ctx.glow,
							CFrame.lookAt(middle + d * radius, middle + d * radius * 2)
						)
						shards[i].Material = Enum.Material.Glass
						shards[i].Transparency = 0.2
					end
					scatter(middle, shards, radius * 1.8, 0.6)
					retire(shards, 0.65, false)
					VfxKit.ring(ctx.root, facing(ctx, middle), ctx.glow, radius, radius * 2.2, 0.3)
					VfxKit.flash(ctx.root, middle, ctx.glow, radius * 1.4, 0.3, ctx.reduce)
					sparks(ctx, middle, 16, 16)
				end)
				retire({ shell }, 0.25, false)
			end)
		end,
		Strike = function(ctx)
			local seconds = ctx.cue.duration
			local top = ctx.to + UP * LANCE_HEIGHT
			local lance = lanceDown(ctx, top + UP * 1.5, 0.15 * ctx.scale)
			lance.Transparency = 0.4
			VfxKit.tween(lance, seconds, {
				Size = VfxKit.MeshSizes.Lance * 0.55 * ctx.scale,
				CFrame = CFrame.new(top) * CFrame.Angles(-math.pi / 2, 0, 0),
				Transparency = 0,
			}, Enum.EasingStyle.Back)
			VfxKit.ring(ctx.root, CFrame.new(top + UP * 1.2), ctx.color, 3 * ctx.scale, 0.8 * ctx.scale, seconds + 0.05)
			if not ctx.reduce then
				task.delay(seconds * 0.4, function()
					arc(ctx, top + UP * 1.5 * ctx.scale, top - UP * 1.5 * ctx.scale, 0.05 * ctx.scale, 1, 0.14)
				end)
			end
			retire({ lance }, seconds + 0.02, false)
			task.delay(seconds, function()
				lance.Transparency = 1
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local top = ctx.to + UP * LANCE_HEIGHT
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 0.9)
			-- The lance drives down into the dais and shatters there.
			local lance = lanceDown(ctx, top, 0.55 * ctx.scale)
			VfxKit.tween(
				lance,
				0.07,
				{ CFrame = CFrame.new(ctx.ground + UP * 1.5) * CFrame.Angles(-math.pi / 2, 0, 0) }
			)
			task.delay(0.08, function()
				retire({ lance }, 0.05)
				local shards: { BasePart } = {}
				for i = 1, if ctx.reduce then 4 else 7 do
					shards[i] = VfxKit.mesh(
						ctx.root,
						"Shard",
						0.8 * ctx.scale,
						if i % 2 == 0 then ctx.glow else hot(ctx, 0.5),
						CFrame.new(ctx.ground + UP)
					)
				end
				scatter(ctx.ground + UP, shards, 4 * s, 0.6)
				retire(shards, 0.65, false)
			end)
			arc(ctx, top + UP * 2, ctx.ground + UP * 0.3, 0.26 * s, 2, 0.4, ctx.glow, 0.8 * ctx.stage)
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.5), 2.6 * s, 0.3, ctx.reduce)
			-- The dais splits in a cross of arcs, turned to face the caster.
			local toward = Vector3.new(ctx.from.X - ctx.ground.X, 0, ctx.from.Z - ctx.ground.Z)
			toward = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zAxis
			local right = toward:Cross(UP)
			for _, d in { toward, -toward, right, -right } do
				arc(
					ctx,
					ctx.ground + UP * 0.2,
					ctx.ground + UP * 0.2 + d * DAIS_TOP * 1.5,
					0.1 * s,
					1,
					0.35,
					hot(ctx, 0.3),
					0.4 * ctx.stage
				)
			end
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.glow, 1, 7 * s, 0.3)
			crawl(ctx, ctx.ground, DAIS_TOP * 1.5, 3, 1)
			scorch(ctx, ctx.ground, DAIS_TOP, 2.2)
			sparks(ctx, ctx.to, math.floor(20 * ctx.power), 20)
			ozone(ctx, ctx.to, 6)
			strobe(ctx, ctx.to, 24, 3.5, 0.8)
			VfxKit.shake(0.3 * ctx.power, 0.3, ctx.reduce)
		end,
	},
}

-- Tempest: Storm Charge. Sparks snap into the hand; lightning leaps from it into the ally (or down onto the caster
-- when they charge themselves), a ring of charge races round their dais and arcs climb them as power rises (the
-- energy's motes spiral in after it).
looks.StormCharge = {
	school = "Tempest",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			charge(ctx, 3)
		end,
		Strike = function(ctx)
			local h = stature(ctx)
			local alone = not ctx.cue.fromId or ctx.cue.fromId == ctx.cue.toId
			local from = if alone then ctx.to + UP * 9 else hand(ctx)
			arc(ctx, from, ctx.to, 0.14 * ctx.scale, 1, 0.35, ctx.glow, if alone then 1.2 * ctx.stage else nil)
			if not ctx.reduce then
				task.delay(0.08, function()
					arc(ctx, from, ctx.to, 0.07 * ctx.scale, 0, 0.2, hot(ctx, 0.4))
				end)
			end
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 1.4)
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.4), 1.6 * ctx.scale, 0.3, ctx.reduce)
			-- A ring of charge races round the dais and pulses; arcs climb the ally from its edge.
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local edge = VfxKit.mesh(ctx.root, "Ring", DAIS_TOP / unit, ctx.glow, CFrame.new(ctx.ground + UP * 0.15))
			edge.Size *= Vector3.new(1, 4, 1)
			VfxKit.animate(ctx.root, 1, function(alpha)
				local pulse = if ctx.reduce then 0.3 else 0.5 + 0.5 * math.cos(alpha * math.pi * 6)
				edge.Transparency = 0.1 + 0.6 * pulse + 0.3 * alpha
			end)
			retire({ edge }, 1.05, false)
			for i = 1, if ctx.reduce then 1 else 3 do
				task.delay(0.1 * i, function()
					local angle = math.random() * math.pi * 2
					local foot = ctx.ground + UP * 0.2 + Vector3.new(math.cos(angle), 0, math.sin(angle)) * DAIS_TOP
					arc(ctx, foot, ctx.to + UP * h * 0.2, 0.07 * ctx.scale, 1, 0.2)
				end)
			end
			climb(ctx, ctx.ground + UP * 0.2, ctx.glow, DAIS_TOP, h * 1.8, 0.8)
			task.delay(0.2, function()
				climb(ctx, ctx.ground + UP * 0.2, ctx.color, DAIS_TOP * 0.8, h * 1.5, 0.8)
			end)
			burst(ctx, CFrame.new(ctx.ground + UP * 0.3), hot(ctx, 0.4), {
				count = ctx.count(18),
				speed = NumberRange.new(3, 7),
				size = 0.18,
				life = 0.8,
				spread = 25,
				drag = 1,
				fade = ctx.color,
			})
			strobe(ctx, ctx.to, 18, 2.5, 1)
		end,
	},
}

-- Tempest: Thunderclap. Sparks snap into the hand between two flashes that clap together; two thunderheads rush
-- together over the target and meet with a deafening crack: a white flash, a short bolt, the air pushed out in rings
-- and the dust kicked off the dais (the stun crackles round the target's head after it).
local CLAP_HEIGHT = 7

looks.Thunderclap = {
	school = "Tempest",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw, frame = charge(ctx, 4)
			local palms: { BasePart } = {}
			for k = 1, 2 do
				local side = if k == 1 then -1 else 1
				local palm = VfxKit.part(
					ctx.root,
					hot(ctx, 0.5),
					Vector3.one * 0.45 * ctx.scale,
					CFrame.new(at + frame.RightVector * side * 1.6 * ctx.scale),
					Enum.PartType.Ball
				)
				palm.Transparency = 0.3
				palms[k] = palm
				task.delay(draw * 0.6, function()
					VfxKit.tween(
						palm,
						draw * 0.4,
						{ CFrame = CFrame.new(at) },
						Enum.EasingStyle.Back,
						Enum.EasingDirection.In
					)
				end)
			end
			if not ctx.reduce then
				task.delay(draw * 0.3, function()
					arc(ctx, palms[1].Position, palms[2].Position, 0.05 * ctx.scale, 0, 0.18)
				end)
			end
			task.delay(draw, function()
				VfxKit.ring(ctx.root, facing(ctx, at), WHITE, 0.4 * ctx.scale, 2.4 * ctx.scale, 0.25)
			end)
			retire(palms, draw + 0.02, false)
			task.delay(draw, function()
				for _, palm in palms do
					palm.Transparency = 1
				end
			end)
		end,
		Strike = function(ctx)
			local seconds = ctx.cue.duration
			local meet = ctx.to + UP * CLAP_HEIGHT
			local side = across(ctx, meet)
			local clouds: { BasePart } = {}
			for k = 1, 2 do
				local sign = if k == 1 then -1 else 1
				local start = meet + side * sign * 7 * ctx.stage
				local holder = VfxKit.part(ctx.root, THUNDER, Vector3.new(3, 2, 3) * ctx.stage, CFrame.new(start))
				holder.Transparency = 1
				local cloud = particles(ctx, holder, THUNDER, {
					count = 0,
					speed = NumberRange.new(0.2, 0.6),
					size = 2,
					life = 0.7,
					texture = T.Smoke,
					glow = 0,
					drag = 2,
				})
				local puff = 2.2 * ctx.stage
				cloud.Size = NumberSequence.new(puff, puff * 1.3)
				cloud.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.2),
					NumberSequenceKeypoint.new(0.6, 0.35),
					NumberSequenceKeypoint.new(1, 1),
				})
				cloud.Rate = ctx.count(40)
				cloud.Enabled = true
				if holder.Parent then
					cloud:Emit(ctx.count(6))
				end
				VfxKit.tween(
					holder,
					seconds,
					{ CFrame = CFrame.new(meet + side * sign * 0.8 * ctx.stage) },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
				task.delay(seconds + 0.05, function()
					cloud.Enabled = false
				end)
				clouds[k] = holder
			end
			if not ctx.reduce then
				task.delay(seconds * 0.55, function()
					arc(ctx, clouds[1].Position, clouds[2].Position, 0.07 * ctx.scale, 1, 0.12, hot(ctx, 0.3))
				end)
			end
			strobe(ctx, meet, 26, 1.5, seconds + 0.1)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local meet = ctx.to + UP * CLAP_HEIGHT
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 0.75)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 0.6)
			VfxKit.flash(ctx.root, meet, WHITE, 3.2 * s, 0.3, ctx.reduce)
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.6), 2.4 * s, 0.3, ctx.reduce)
			arc(ctx, meet, ctx.ground + UP * 0.3, 0.3 * s, 2, 0.3, hot(ctx, 0.3), 1 * ctx.stage)
			-- The air pushed out: rings facing the camera, one after another, and one along the ground.
			for i = 0, if ctx.reduce then 0 else 2 do
				task.delay(0.06 * i, function()
					VfxKit.ring(
						ctx.root,
						facing(ctx, meet),
						if i == 1 then ctx.glow else WHITE,
						1,
						(9 - 2 * i) * s,
						0.35
					)
				end)
			end
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), WHITE, 1, 10 * s, 0.4)
			-- The clouds blown apart, and the dust kicked off the dais.
			haze(burst(ctx, CFrame.new(meet), THUNDER, {
				count = ctx.count(14),
				speed = NumberRange.new(8, 14),
				size = 2,
				life = 0.9,
				texture = T.Smoke,
				glow = 0,
				drag = 4,
			}))
			haze(burst(ctx, CFrame.new(ctx.ground + UP * 0.4), OZONE, {
				count = ctx.count(16),
				speed = NumberRange.new(8, 14),
				size = 1.4,
				life = 0.8,
				texture = T.Smoke,
				glow = 0.2,
				spread = 88,
				drag = 5,
			}))
			crawl(ctx, ctx.ground, DAIS_TOP * 1.4, 3, 0.8)
			scorch(ctx, ctx.ground, DAIS_TOP * 0.9, 2)
			sparks(ctx, ctx.to, math.floor(16 * ctx.power), 18)
			strobe(ctx, ctx.to, 30, 5, 0.7)
			VfxKit.shake(0.55 * ctx.power, 0.4, ctx.reduce)
		end,
	},
}

-- Tempest: Chain Surge. Sparks snap into the hand; lightning leaps from it to the floor and hops across the arena in
-- three jumps to the target's dais; there it surges up round the target from every side (and when the target is
-- already afflicted, a second surge comes down from above as the bonus lands).
local HOPS = 3

looks.ChainSurge = {
	school = "Tempest",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			charge(ctx, 4)
		end,
		Strike = function(ctx)
			local seconds = ctx.cue.duration
			local start = if ctx.cue.fromId and ctx.cue.fromId ~= ctx.cue.toId then hand(ctx) else ctx.to + UP * 8
			local home = if ctx.cue.fromId then ArenaView.groundPoint(ctx.view, ctx.cue.fromId) else nil
			local floorY = ctx.ground.Y - ArenaBlueprint.DaisHeight + 0.15
			local from = home or ctx.ground
			local toward = Vector3.new(from.X - ctx.ground.X, 0, from.Z - ctx.ground.Z)
			toward = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zAxis
			local edge = ctx.ground + toward * DAIS_TOP + UP * 0.15
			local side = toward:Cross(UP) * sideOf(ctx)
			local stops = { start }
			for i = 1, HOPS - 1 do
				local p = from:Lerp(ctx.ground, i / HOPS) + side * (if i % 2 == 0 then -1 else 1) * 2 * ctx.stage
				stops[i + 1] = Vector3.new(p.X, floorY, p.Z)
			end
			stops[HOPS + 1] = edge
			for i = 1, HOPS do
				task.delay(seconds * (i - 1) / HOPS, function()
					arc(ctx, stops[i], stops[i + 1], 0.12 * ctx.scale, 1, 0.3)
					local land = stops[i + 1]
					VfxKit.flash(ctx.root, land, hot(ctx, 0.4), 0.9 * ctx.scale, 0.2, ctx.reduce)
					VfxKit.ring(ctx.root, CFrame.new(land + UP * 0.05), ctx.glow, 0.4, 2.2 * ctx.scale, 0.3)
					burst(ctx, CFrame.new(land), hot(ctx, 0.5), {
						count = ctx.count(8),
						speed = NumberRange.new(4, 8),
						size = 0.18,
						life = 0.4,
						spread = 70,
						accel = -UP * 12,
					})
				end)
			end
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local surge = ctx.cue.scale >= 1.6 -- the bonus on an afflicted target (it lands as a 200+ hit)
			local h = stature(ctx)
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, if surge then 0.85 else 1)
			local count = if ctx.reduce then 3 elseif surge then 6 else 4
			local spin = math.random() * math.pi
			for i = 1, count do
				local angle = spin + i * math.pi * 2 / count
				local foot = ctx.ground + UP * 0.2 + Vector3.new(math.cos(angle), 0, math.sin(angle)) * DAIS_TOP
				arc(ctx, foot, ctx.to + UP * h * 0.3, 0.1 * s, 1, 0.35)
			end
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.5), 2.4 * s, 0.3, ctx.reduce)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.glow, 1, 6 * s, 0.3)
			climb(ctx, ctx.ground + UP * 0.2, ctx.glow, DAIS_TOP, h * 2, 0.6)
			if surge then
				task.delay(0.15, function()
					local channel =
						arc(ctx, ctx.to + UP * 12, ctx.ground + UP * 0.3, 0.24 * s, 3, 0.4, ctx.glow, 1.4 * ctx.stage)
					if not ctx.reduce then
						task.delay(0.08, function()
							restrike(ctx, channel, 0.16 * s, 0.12)
						end)
					end
					VfxKit.flash(ctx.root, ctx.to, WHITE, 3 * s, 0.3, ctx.reduce)
					VfxKit.ring(ctx.root, facing(ctx, ctx.to), ctx.color, 1, 6 * s, 0.35)
					climb(ctx, ctx.ground + UP * 0.2, ctx.color, DAIS_TOP * 1.2, h * 2.4, 0.7)
					sparks(ctx, ctx.to, 20, 20)
					VfxKit.shake(0.2 * ctx.power, 0.25, ctx.reduce)
				end)
			end
			crawl(ctx, ctx.ground, DAIS_TOP * 1.5, if surge then 5 else 3, 1.1)
			scorch(ctx, ctx.ground, DAIS_TOP, 2.2)
			sparks(ctx, ctx.to, math.floor(18 * ctx.power), 18)
			ozone(ctx, ctx.to, 6)
			strobe(ctx, ctx.to, 24, if surge then 5 else 3.5, if surge then 1.1 else 0.8)
			VfxKit.shake(0.3 * ctx.power, 0.3, ctx.reduce)
		end,
	},
}

-- Tempest: Conductive Mark. Sparks snap into the hand inside a spinning ring; for each enemy an arc leaps from the
-- hand, four conductor sparks light on its dais where the mark's brackets will close in, and arcs jump round them
-- and up into the enemy, crackling as the charge holds.
looks.ConductiveMark = {
	school = "Tempest",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw, frame = charge(ctx, 3)
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local rings: { BasePart } = {}
			for k = 1, 2 do
				local ring = VfxKit.mesh(
					ctx.root,
					"Ring",
					(0.9 + 0.35 * k) * ctx.scale / unit,
					if k == 1 then ctx.glow else ctx.color,
					CFrame.new(at)
				)
				ring.Size *= Vector3.new(1, 3, 1)
				rings[k] = ring
			end
			VfxKit.animate(ctx.root, draw, function(alpha)
				for k, ring in rings do
					local turn = if ctx.reduce then 0 else alpha * 9 * (if k == 1 then 1 else -1)
					ring.CFrame = CFrame.lookAt(at, at + frame.LookVector)
						* CFrame.Angles(math.rad(90) + 0.4 * k, turn, 0)
				end
			end)
			retire(rings, draw + 0.02, false)
			task.delay(draw, function()
				for _, ring in rings do
					ring.Transparency = 1
				end
			end)
		end,
		Strike = function(ctx)
			local h = stature(ctx)
			local from = if ctx.cue.fromId and ctx.cue.fromId ~= ctx.cue.toId then hand(ctx) else ctx.to + UP * 8
			arc(ctx, from, ctx.to, 0.1 * ctx.scale, 0, 0.25)
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 1.5)
			task.delay(0.08, function()
				VfxKit.flash(ctx.root, ctx.to, ctx.glow, 1.4 * ctx.scale, 0.25, ctx.reduce)
				-- The conductors: four sparks on the dais diagonals (where the mark's brackets close in).
				local nodes: { BasePart } = {}
				local spots: { Vector3 } = {}
				for i = 1, 4 do
					local angle = i * math.pi / 2 + math.rad(45)
					local at = ctx.ground
						+ UP * 0.45
						+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * DAIS_TOP * 0.85
					spots[i] = at
					local node = VfxKit.part(
						ctx.root,
						hot(ctx, 0.5),
						Vector3.one * 0.3 * ctx.scale,
						CFrame.new(at) * CFrame.Angles(math.rad(45), 0, math.rad(45))
					)
					nodes[i] = node
				end
				local holder = nodes[1]
				LookKit.light(holder, ctx.glow, 10, 1.5)
				local rounds = if ctx.reduce then 1 else 3
				for r = 0, rounds - 1 do
					task.delay(0.4 * r, function()
						for i = 1, 4 do
							if r == 0 or i % 2 == r % 2 then
								arc(
									ctx,
									spots[i],
									spots[i % 4 + 1],
									0.05 * ctx.scale,
									0,
									0.18,
									hot(ctx, 0.3),
									0.3 * ctx.stage
								)
							end
						end
						local i = math.random(1, 4)
						arc(ctx, spots[i], ctx.to - UP * h * 0.2, 0.05 * ctx.scale, 0, 0.16)
					end)
				end
				VfxKit.animate(ctx.root, 1.5, function(alpha)
					for _, node in nodes do
						node.Transparency = if alpha > 0.7
							then (alpha - 0.7) / 0.3
							elseif ctx.reduce then 0
							else (if math.random() < 0.2 then 0.6 else 0)
					end
				end)
				retire(nodes, 1.55, false)
			end)
		end,
	},
}

-- A drake of lightning: a crackling body of jagged links, a spear of a head with swept horns and white eyes, and two
-- wings of light that beat as it flies.
type Drake = {
	core: { BasePart },
	glow: { BasePart },
	head: BasePart,
	horns: { BasePart },
	eyes: { BasePart },
	wings: { BasePart },
	span: number,
	size: number,
	seed: number,
}

local LINKS = 7
local LINK_GAP = 0.06 -- how far (of the path) each link trails the one before
local DRAKE_SIZE = 1.5 -- times the stage: big enough to read as a beast from the battle camera
local DRAKE_GLOW = 0.35 -- the body's halo transparency

local function drake(ctx: Context, size: number, at: Vector3): Drake
	local core: { BasePart }, glow: { BasePart } = {}, {}
	for i = 1, LINKS do
		local k = 1 - (i - 1) / LINKS * 0.65
		core[i] = VfxKit.part(ctx.root, hot(ctx, 0.6), Vector3.new(0.24, 0.24, 1) * size * k, CFrame.new(at))
		glow[i] = VfxKit.part(ctx.root, ctx.color, Vector3.new(0.8, 0.8, 1) * size * k, CFrame.new(at))
		glow[i].Transparency = DRAKE_GLOW
	end
	local horns: { BasePart }, eyes: { BasePart }, wings: { BasePart } = {}, {}, {}
	for k = 1, 2 do
		horns[k] = VfxKit.mesh(ctx.root, "Shard", 1.1 * size, ctx.glow, CFrame.new(at))
		eyes[k] = VfxKit.part(ctx.root, WHITE, Vector3.one * 0.2 * size, CFrame.new(at), Enum.PartType.Ball)
		wings[k] = VfxKit.mesh(ctx.root, "Slash", 0.6 * size, ctx.glow, CFrame.new(at))
		wings[k].Transparency = 0.3
	end
	return {
		core = core,
		glow = glow,
		head = VfxKit.mesh(ctx.root, "Lance", 0.36 * size, hot(ctx, 0.45), CFrame.new(at)),
		horns = horns,
		eyes = eyes,
		wings = wings,
		span = VfxKit.MeshSizes.Slash.X * 0.6 * size,
		size = size,
		seed = math.random() * 100,
	}
end

local function drakeParts(d: Drake): { BasePart }
	local pieces = table.clone(d.core)
	for _, piece in d.glow do
		table.insert(pieces, piece)
	end
	table.insert(pieces, d.head)
	for k = 1, 2 do
		table.insert(pieces, d.horns[k])
		table.insert(pieces, d.eyes[k])
		table.insert(pieces, d.wings[k])
	end
	return pieces
end

-- Sets the drake along `path` with its head at `t` and each link LINK_GAP behind the last; links past the path's end
-- are gone (into the target). Its body crackles (each link jumps off the path a little every frame) and its wings beat.
local function pose(ctx: Context, d: Drake, path: (number) -> Vector3, t: number, fallback: Vector3, clock: number)
	local s = d.size
	local points: { Vector3 } = {}
	for i = 0, LINKS do
		local u = math.clamp(t - i * LINK_GAP, 0, 1)
		local p = path(u)
		if i > 0 and not ctx.reduce then
			local jolt = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
			p += jolt * 0.6 * s * (0.3 + i / LINKS)
		end
		points[i + 1] = p
	end
	for i = 1, LINKS do
		local a, b = points[i], points[i + 1]
		local gone = t - i * LINK_GAP >= 1
		local length = (b - a).Magnitude
		if gone or length < 1e-3 then
			d.core[i].Transparency, d.glow[i].Transparency = 1, 1
		else
			local frame = CFrame.lookAt((a + b) / 2, b)
			d.core[i].CFrame = frame
			d.core[i].Size = Vector3.new(d.core[i].Size.X, d.core[i].Size.Y, length + 0.1)
			d.glow[i].CFrame = frame
			d.glow[i].Size = Vector3.new(d.glow[i].Size.X, d.glow[i].Size.Y, length + 0.2)
		end
	end
	local head = LookKit.along(path, math.clamp(t, 0, 1), fallback)
	local shoulder = LookKit.along(path, math.clamp(t - LINK_GAP * 1.5, 0, 1), fallback)
	d.head.CFrame = head * CFrame.new(0, 0, -0.3 * s)
	local flap = if ctx.reduce then 0.25 else math.sin(clock * 16 + d.seed) * 0.7
	for k = 1, 2 do
		local side = if k == 1 then -1 else 1
		d.horns[k].CFrame = head
			* CFrame.new(side * 0.22 * s, 0.25 * s, 0.35 * s)
			* CFrame.Angles(math.rad(155), math.rad(side * 18), 0)
		d.eyes[k].CFrame = head * CFrame.new(side * 0.17 * s, 0.13 * s, -0.55 * s)
		d.wings[k].CFrame = shoulder
			* CFrame.Angles(0, 0, side * flap)
			* CFrame.new(side * d.span * 0.45, 0, 0.2 * s)
			* CFrame.Angles(0, side * math.rad(25), 0)
	end
	if t >= 1 then
		d.head.Transparency = 1
		for k = 1, 2 do
			d.horns[k].Transparency, d.eyes[k].Transparency, d.wings[k].Transparency = 1, 1, 1
		end
	end
end

-- Tempest: Thunder Drake. A thunderhead boils up over the enemy row and lightning climbs into it from the caster's
-- hand; a drake of lightning wheels inside it, then dives onto each enemy in turn, its wings beating; each crash
-- throws up a column of lightning, rings and arcs over the ground, burns a fern into the dais, and the drake leaps
-- back up into the storm for the next.
looks.ThunderDrake = {
	school = "Tempest",
	life = 3.8,
	beats = {
		Rune = function(ctx)
			local at, draw = charge(ctx, 5)
			local frame, width = stormOver(ctx)
			thunderhead(ctx, frame, width, 3.6)
			task.delay(draw * 0.45, function()
				arc(ctx, at, frame.Position - UP * 0.5, 0.12 * ctx.scale, 2, 0.3, ctx.glow, 1.6 * ctx.stage)
			end)
			-- The drake wheels inside the cloud before it dives.
			if ctx.reduce then
				return
			end
			local d = drake(ctx, ctx.stage * DRAKE_SIZE, frame.Position)
			local pieces = drakeParts(d)
			for _, piece in pieces do
				piece.Transparency = 1
			end
			-- Under the cloud's belly, in clear air, where the smoke does not hide it.
			local center = frame.Position - UP * 3.5
			local radius = math.min(width * 0.3, 5 * ctx.stage)
			local function path(u: number): Vector3
				local angle = u * math.pi * 1.6
				return center
					+ Vector3.new(math.cos(angle) * radius, math.sin(u * math.pi) * 1.2, math.sin(angle) * radius * 0.6)
			end
			local wheel = draw * 0.55
			task.delay(draw - wheel, function()
				local start = os.clock()
				VfxKit.animate(ctx.root, wheel, function(alpha)
					for _, piece in d.core do
						piece.Transparency = 0
					end
					for _, piece in d.glow do
						piece.Transparency = DRAKE_GLOW
					end
					d.head.Transparency = 0
					for k = 1, 2 do
						d.horns[k].Transparency, d.eyes[k].Transparency, d.wings[k].Transparency = 0, 0, 0.3
					end
					pose(ctx, d, path, 0.45 + alpha * 0.5, frame.RightVector, os.clock() - start)
				end)
				task.delay(wheel, function()
					retire(pieces, 0.05)
				end)
			end)
			task.delay(draw - 0.1, function()
				VfxKit.sound(ctx.root, "SfxStaticCrack", center, 0.6)
			end)
		end,
		Strike = function(ctx)
			local seconds = ctx.cue.duration
			local side = across(ctx, ctx.to) * sideOf(ctx)
			-- From under the cloud's belly (not inside the smoke), rearing up a little before the dive.
			local p0 = ctx.to + UP * (CLOUD_HEIGHT - 3.5) + side * 6 * ctx.stage
			local p1 = ctx.to + UP * (CLOUD_HEIGHT - 1) - side * 1 * ctx.stage
			local p2 = ctx.to
			local function path(u: number): Vector3
				local v = 1 - u
				return p0 * v * v + p1 * 2 * v * u + p2 * u * u
			end
			local d = drake(ctx, ctx.stage * DRAKE_SIZE, p0)
			local tail = LINKS * LINK_GAP
			local start = os.clock()
			VfxKit.animate(ctx.root, seconds * (1 + tail), function(alpha)
				local time = alpha * seconds * (1 + tail)
				local t = if time <= seconds then (time / seconds) ^ 1.3 else 1 + (time - seconds) / seconds
				pose(ctx, d, path, t, -UP, os.clock() - start)
			end)
			retire(drakeParts(d), seconds * (1 + tail) + 0.05, false)
			VfxKit.flash(ctx.root, p0, ctx.glow, 2 * ctx.scale, 0.25, ctx.reduce)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local sky = ctx.to + UP * (CLOUD_HEIGHT + 2)
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 0.8)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 0.7)
			local channel = arc(ctx, sky, ctx.ground + UP * 0.3, 0.32 * s, 3, 0.45, ctx.glow, 1.4 * ctx.stage)
			if not ctx.reduce then
				task.delay(0.1, function()
					restrike(ctx, channel, 0.22 * s, 0.12)
				end)
			end
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.5), 3 * s, 0.35, ctx.reduce)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.glow, 1, 9 * s, 0.35)
			task.delay(0.08, function()
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.color, 0.8, 6 * s, 0.4)
				VfxKit.ring(ctx.root, facing(ctx, ctx.to), WHITE, 1, 5 * s, 0.3)
			end)
			-- The drake leaps back up into the storm.
			if not ctx.reduce then
				local side = across(ctx, ctx.to) * -sideOf(ctx)
				task.delay(0.12, function()
					arc(ctx, ctx.to, sky + side * 4 * ctx.stage, 0.14 * ctx.scale, 1, 0.25, hot(ctx, 0.3))
				end)
			end
			crawl(ctx, ctx.ground, DAIS_TOP * 1.8, 4, 1.2)
			scorch(ctx, ctx.ground, DAIS_TOP, 2.4)
			haze(burst(ctx, CFrame.new(ctx.ground + UP * 0.4), OZONE, {
				count = ctx.count(12),
				speed = NumberRange.new(6, 12),
				size = 1.4,
				life = 0.8,
				texture = T.Smoke,
				glow = 0.2,
				spread = 88,
				drag = 5,
			}))
			sparks(ctx, ctx.to, math.floor(16 * ctx.power), 24)
			ozone(ctx, ctx.to, 8)
			strobe(ctx, ctx.to, 30, 5, 1)
			VfxKit.shake(0.3 * ctx.power, 0.4, ctx.reduce)
		end,
	},
}

-- Tempest (the Stormbound Colossus): Stormbreak. The storm it gathered churns over it, lightning climbing from it into
-- the cloud; then the storm breaks over every foe: a thunderhead over each, a downburst rushing down, rain lashing,
-- bolts stabbing round them and the great bolt onto them. A boss's blow: it is sized for the storm, not its cost.
local BREAK = 1.35 -- Stormbreak's size against a 1-energy look

looks.Stormbreak = {
	school = "Tempest",
	life = 3.8,
	beats = {
		Rune = function(ctx)
			local at, draw = charge(ctx, 5)
			local over = ctx.from + UP * CLOUD_HEIGHT
			thunderhead(ctx, CFrame.new(over), 16, draw + 1)
			for i = 1, if ctx.reduce then 1 else 3 do
				task.delay(draw * (0.2 + 0.25 * i), function()
					arc(
						ctx,
						at,
						over + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 8,
						0.12 * ctx.scale,
						2,
						0.25
					)
				end)
			end
			haze(burst(ctx, CFrame.new(ctx.ground + UP * 0.4), OZONE, {
				count = ctx.count(14),
				speed = NumberRange.new(6, 10),
				size = 1.6,
				life = 1.2,
				texture = T.Smoke,
				glow = 0.2,
				spread = 88,
				drag = 3,
			}))
			task.delay(draw, function()
				VfxKit.flash(ctx.root, over, ctx.glow, 4 * ctx.stage, 0.3, ctx.reduce)
				VfxKit.sound(ctx.root, "SfxStaticCrack", over, 0.6)
			end)
		end,
		Strike = function(ctx)
			local seconds = ctx.cue.duration
			local big = ctx.stage * BREAK
			local sky = ctx.to + UP * CLOUD_HEIGHT
			local cloud = thunderhead(ctx, CFrame.new(sky), 9 * BREAK, seconds + 1.4)
			-- Rain lashing down out of it.
			local rain = particles(ctx, cloud, hot(ctx, 0.6), {
				count = 0,
				speed = NumberRange.new(30, 40),
				size = 0.1,
				life = 0.3,
				spread = 6,
			})
			rain.EmissionDirection = Enum.NormalId.Bottom
			rain.Squash = NumberSequence.new(-2.5)
			rain.Transparency = NumberSequence.new(0.4, 0.8)
			rain.Rate = ctx.count(70)
			rain.Enabled = true
			task.delay(seconds + 0.8, function()
				rain.Enabled = false
			end)
			-- The downburst: a ring of wind rushing down from the cloud and spreading over the dais.
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local gust = VfxKit.mesh(ctx.root, "Ring", 2 * big / unit, OZONE, CFrame.new(sky - UP))
			gust.Size *= Vector3.new(1, 5, 1)
			gust.Transparency = 0.3
			VfxKit.tween(gust, seconds, {
				CFrame = CFrame.new(ctx.ground + UP * 0.3),
				Size = VfxKit.MeshSizes.Ring * (DAIS_TOP * 2 / unit) * Vector3.new(1, 5, 1),
				Transparency = 0.6,
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(seconds, function()
				VfxKit.tween(gust, 0.3, { Size = gust.Size * 1.6, Transparency = 1 })
			end)
			retire({ gust }, seconds + 0.35, false)
			-- Bolts stabbing down round the target.
			local spin = math.random() * math.pi * 2
			for i = 1, if ctx.reduce then 1 else 2 do
				task.delay(seconds * 0.25 * i, function()
					local angle = spin + i * 2.4
					local spot = ctx.ground
						- UP * (ArenaBlueprint.DaisHeight - 0.2)
						+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * (DAIS_TOP + 2.5)
					arc(ctx, sky + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 3, spot, 0.14 * big, 1, 0.25)
					VfxKit.ring(ctx.root, CFrame.new(spot + UP * 0.05), ctx.glow, 0.4, 2.4 * big, 0.3)
				end)
			end
		end,
		Impact = function(ctx)
			local s = ctx.stage * BREAK * math.clamp(ctx.cue.scale, 0.8, 1.2)
			local sky = ctx.to + UP * CLOUD_HEIGHT
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 0.7)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 0.55)
			local channel = arc(ctx, sky, ctx.ground + UP * 0.3, 0.3 * s, 3, 0.45, ctx.glow, 1.6 * ctx.stage)
			if not ctx.reduce then
				task.delay(0.09, function()
					restrike(ctx, channel, 0.2 * s, 0.12)
				end)
				task.delay(0.22, function()
					restrike(ctx, channel, 0.12 * s, 0.1)
				end)
			end
			VfxKit.flash(ctx.root, ctx.to, hot(ctx, 0.5), 3 * s, 0.35, ctx.reduce)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.glow, 1, 8 * s, 0.35)
			task.delay(0.08, function()
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.color, 0.8, 5.5 * s, 0.4)
			end)
			crawl(ctx, ctx.ground, DAIS_TOP * 1.8, 4, 1.2)
			scorch(ctx, ctx.ground, DAIS_TOP, 2.4)
			sparks(ctx, ctx.to, 30, 22)
			ozone(ctx, ctx.to, 8)
			strobe(ctx, ctx.to, 30, 5, 1)
			VfxKit.shake(0.55, 0.45, ctx.reduce)
		end,
	},
}

return table.freeze(looks)
