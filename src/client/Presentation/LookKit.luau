--!strict
-- Shared pieces for the signature spell looks (A: VFX overhaul). Owner: A.
-- SpellLooks plays a look's beat with a Context; each school's looks (EmberLooks, ...) build their beats from VfxKit
-- and these helpers. Sizes are authored at arm's length; STAGE grows every size, reach and particle for the battle
-- camera, which sits about 50 studs from the enemy row (seen in Studio: at 1x an impact was a dot).

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local VfxKit = require("./VfxKit")

export type Context = {
	view: ArenaView.ArenaView,
	root: Model,
	cue: EffectPlan.Cue,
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

export type Beat = (Context) -> ()
export type Look = { school: string, life: number, beats: { [string]: Beat } }

local LookKit = {}

LookKit.STAGE = 1.8
LookKit.WHITE = Color3.new(1, 1, 1)
LookKit.UP = Vector3.yAxis
LookKit.FLAT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder's axis upright, for discs on the ground
LookKit.DAIS_TOP = ArenaBlueprint.DaisRadius - 0.2 -- discs and pieces on the ground stay on the dais

local UP = LookKit.UP
local FLAT, DAIS_TOP = LookKit.FLAT, LookKit.DAIS_TOP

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

function LookKit.burst(ctx: Context, at: CFrame, color: Color3, o: VfxKit.BurstOptions): ParticleEmitter
	return VfxKit.burst(ctx.root, at, color, staged(ctx, o))
end

function LookKit.particles(ctx: Context, holder: BasePart, color: Color3, o: VfxKit.BurstOptions): ParticleEmitter
	return VfxKit.particles(holder, color, staged(ctx, o))
end

-- A stream of particles from `holder` at `rate` a second (trimmed like counts), on until switched off.
function LookKit.stream(
	ctx: Context,
	holder: BasePart,
	color: Color3,
	rate: number,
	o: VfxKit.BurstOptions
): ParticleEmitter
	local emitter = LookKit.particles(ctx, holder, color, o)
	emitter.Rate = ctx.count(rate)
	emitter.Enabled = true
	return emitter
end

-- The caster's hand (where a cast starts) and the frame it faces along.
function LookKit.hand(ctx: Context): (Vector3, CFrame)
	local frame = ctx.cue.fromId and ArenaView.castFrame(ctx.view, ctx.cue.fromId)
	if frame then
		return frame.Position + frame.LookVector * 1.4, frame
	end
	return ctx.from, CFrame.lookAt(ctx.from, ctx.to)
end

-- The flight from caster to target over the beat, along a shallow arc; `place(cframe, alpha)` moves the pieces.
function LookKit.fly(ctx: Context, arc: number, place: (CFrame, number) -> (), style: string?)
	local from, to = ctx.from, ctx.to
	VfxKit.animate(ctx.root, ctx.cue.duration, function(alpha)
		local a = if style == "accelerate" then alpha * alpha else alpha
		local at = from:Lerp(to, a) + UP * math.sin(math.pi * a) * arc
		local ahead = from:Lerp(to, math.min(a + 0.05, 1)) + UP * math.sin(math.pi * math.min(a + 0.05, 1)) * arc
		local look = if (ahead - at).Magnitude > 1e-3 then ahead else at + (to - from).Unit
		place(CFrame.lookAt(at, look), alpha)
	end)
end

-- A frame at `path(t)` facing along the path (or along `fallback` where the path stands still).
function LookKit.along(path: (number) -> Vector3, t: number, fallback: Vector3): CFrame
	local here = path(t)
	local ahead = path(math.min(t + 0.02, 1))
	if (ahead - here).Magnitude < 1e-3 then
		ahead = here - path(math.max(t - 0.02, 0)) + here
	end
	if (ahead - here).Magnitude < 1e-3 then
		ahead = here + fallback
	end
	return CFrame.lookAt(here, ahead)
end

-- Pieces that fly outward from `at`, tumbling, and fade: debris for shatters and bursts.
function LookKit.scatter(at: Vector3, pieces: { BasePart }, reach: number, seconds: number)
	local rng = Random.new()
	for _, piece in pieces do
		local direction = rng:NextUnitVector()
		direction = Vector3.new(direction.X, math.abs(direction.Y) * 0.8 + 0.2, direction.Z).Unit
		local goal = CFrame.lookAt(at + direction * reach * rng:NextNumber(0.6, 1), at + direction * reach * 2)
			* CFrame.Angles(rng:NextNumber(-3, 3), rng:NextNumber(-3, 3), 0)
		VfxKit.tween(piece, seconds, { CFrame = goal, Transparency = 1 }, Enum.EasingStyle.Quart)
	end
end

-- A light on `part` that lights the arena around it.
function LookKit.light(part: BasePart, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = color, math.min(range, 40), brightness, false
	light.Parent = part
	return light
end

-- How big a hit lands. A visual's scale was sized for the plain template effects; a look already grows with power
-- (the spell's cost), so the scale only nudges it (seen in Studio: at Inferno's 2.2 a strike swallowed the row).
function LookKit.hit(ctx: Context): number
	return ctx.scale * math.clamp(ctx.cue.scale, 0.8, 1.2)
end

-- Where the camera is, for brands, rings and emblems that should read face-on from any seat.
function LookKit.eye(ctx: Context): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else ctx.from + Vector3.new(0, 10, -30)
end

-- A frame at `at` whose up faces the camera (a ring on it is a full circle on screen).
function LookKit.facing(ctx: Context, at: Vector3): CFrame
	return CFrame.lookAt(at, LookKit.eye(ctx)) * CFrame.Angles(math.rad(90), 0, 0)
end

-- Pieces done with their part: hidden now (unless `hide` is false, for pieces still fading) and removed once their
-- trails and particles have faded, so a long look doesn't hold its share of the part budget.
function LookKit.retire(pieces: { BasePart }, after: number, hide: boolean?)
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

-- Motes streak in from all round to `at` over `seconds`: the charge before a cast lets go. Reduce motion skips it.
function LookKit.gather(ctx: Context, at: Vector3, color: Color3, count: number, seconds: number)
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
	LookKit.retire(motes, seconds + 0.25, false)
end

-- A disc of glowing ground at `at` (a dais top): it spreads, turns from `colors[1]` to `colors[2]` and then to
-- `colors[3]` as it fades. Scorched ground cools to char; frost pales; a hearth's glow just fades.
function LookKit.pool(ctx: Context, at: Vector3, radius: number, seconds: number, colors: { Color3 }, clear: number?)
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
	LookKit.retire({ disc }, seconds + 0.05, false)
end

-- Light that lingers where a spell hit and dies away, flickering like firelight unless `steady` (and always steady
-- with reduce motion).
function LookKit.afterglow(
	ctx: Context,
	at: Vector3,
	color: Color3,
	range: number,
	brightness: number,
	seconds: number,
	steady: boolean?
)
	local holder = VfxKit.part(ctx.root, color, Vector3.one * 0.2, CFrame.new(at))
	holder.Transparency = 1
	local light = LookKit.light(holder, color, range, brightness)
	local seed = math.random() * 100
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local flicker = if ctx.reduce or steady then 1 else 0.75 + 0.5 * math.noise(seed, alpha * seconds * 9)
		light.Brightness = brightness * (1 - alpha) ^ 1.5 * flicker
	end)
	LookKit.retire({ holder }, seconds + 0.05, false)
end

-- Smoke or mist that hangs in view: see-through from the start, so a column or a cloud reads as haze, not a blot
-- (seen in Studio: at full strength the wyrm's smoke was a dark blob).
function LookKit.haze(emitter: ParticleEmitter): ParticleEmitter
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	return emitter
end

-- A projectile's light breathes like a real flame (steady with reduce motion).
function LookKit.flicker(ctx: Context, light: PointLight, seconds: number)
	if ctx.reduce then
		return
	end
	local base = light.Brightness
	local seed = math.random() * 100
	VfxKit.animate(ctx.root, seconds, function(alpha)
		light.Brightness = base * (0.8 + 0.4 * math.noise(seed, alpha * seconds * 10))
	end)
end

-- A trail from the tip of a feather, dart or shard (its -Z end) instead of its middle.
function LookKit.tipTrail(part: BasePart, color: Color3, width: number, life: number, fade: Color3): Trail
	local trail = VfxKit.trail(part, color, width, life, fade)
	local a0, a1 = trail.Attachment0 :: Attachment, trail.Attachment1 :: Attachment
	a0.Position += Vector3.new(0, 0, -part.Size.Z / 2)
	a1.Position += Vector3.new(0, 0, -part.Size.Z / 2)
	return trail
end

-- A flat ring that climbs from `at` to `height` above it, narrowing as it fades: fire or power rising.
function LookKit.climb(ctx: Context, at: Vector3, color: Color3, radius: number, height: number, seconds: number)
	local unit = VfxKit.MeshSizes.Ring.X / 2
	local ring = VfxKit.mesh(ctx.root, "Ring", radius / unit, color, CFrame.new(at))
	ring.Transparency = 0.1
	VfxKit.tween(ring, seconds, {
		CFrame = CFrame.new(at + UP * height),
		Size = VfxKit.MeshSizes.Ring * (radius * 0.35 / unit),
		Transparency = 1,
	})
	LookKit.retire({ ring }, seconds + 0.05, false)
end

-- Everyone on the target's side who is still standing (from the battle snapshot), for spells on a whole team; just
-- the target when the arena has no snapshot.
function LookKit.teamOf(ctx: Context): { string }
	local snapshot = ctx.view and ctx.view.snapshot
	local ids = {}
	if snapshot then
		local team = nil
		for _, p in snapshot.participants do
			if p.id == ctx.cue.toId then
				team = p.team
			end
		end
		for _, p in snapshot.participants do
			if team and p.team == team and p.health > 0 then
				table.insert(ids, p.id)
			end
		end
	end
	if #ids == 0 then
		ids = { ctx.cue.toId }
	end
	return ids
end

return table.freeze(LookKit)
