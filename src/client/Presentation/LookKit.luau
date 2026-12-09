--!strict
-- Shared pieces for the signature spell looks (A: VFX overhaul). Owner: A.
-- SpellLooks plays a look's beat with a Context; each school's looks (EmberLooks, ...) build their beats from VfxKit
-- and these helpers. Sizes are authored at arm's length; STAGE grows every size, reach and particle for the battle
-- camera, which sits about 50 studs from the enemy row (seen in Studio: at 1x an impact was a dot).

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

local UP = LookKit.UP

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
