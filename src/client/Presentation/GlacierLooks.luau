--!strict
-- Glacier's signature looks (A: VFX overhaul; batch 2). Owner: A.
-- Glacier is cold that forms and holds: crystal that grows along clean facets and locks into place, frost that creeps
-- over the dais and etches a six-armed flake, mist that sinks and rolls along the ground instead of rising, diamond
-- dust that glints as it drifts down, and a still light (ice never flickers). Its hits shatter; its wards are sent
-- from the caster, assemble round an ally and stand facing the foes. A status that lands after a beat (a freeze, the
-- taunt's call, the mirror's panes) keeps its own look (StatusVisuals) and plays right after these beats, and the
-- lasting bubble is the shield's plain aura, so a ward's look is the moment it forms.

local ArenaView = require("./ArenaView")
local LookKit = require("./LookKit")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local VfxKit = require("./VfxKit")

type Context = LookKit.Context
type Look = LookKit.Look

local WHITE, UP = LookKit.WHITE, LookKit.UP
local T = VfxKit.Textures
local burst, particles, stream, hand, fly, scatter =
	LookKit.burst, LookKit.particles, LookKit.stream, LookKit.hand, LookKit.fly, LookKit.scatter
local hit, facing, retire, gather, pool, afterglow, haze, climb =
	LookKit.hit,
	LookKit.facing,
	LookKit.retire,
	LookKit.gather,
	LookKit.pool,
	LookKit.afterglow,
	LookKit.haze,
	LookKit.climb
local DAIS_TOP, FLAT = LookKit.DAIS_TOP, LookKit.FLAT
local DEEP = Color3.fromRGB(30, 90, 140) -- ice in shadow: where frost goes as it fades
local MIST = Color3.fromRGB(200, 228, 240) -- cold mist
local STORM = Color3.fromRGB(92, 108, 132) -- a hail cloud
local STEAM = Color3.fromRGB(240, 244, 248) -- burns put out
local EMBER = Palette.color("Burn") -- a burn, as Winter's Grace puts it out

local looks: { [string]: Look } = {}

-- The school's glow paled toward white: crystal faces, frost and hail.
local function pale(ctx: Context, k: number): Color3
	return ctx.glow:Lerp(WHITE, k)
end

-- How tall the target stands above its dais (its aim height): wards fit the body, not the spell's power.
local function stature(ctx: Context): number
	return math.max(ctx.to.Y - ctx.ground.Y, 2)
end

-- Cold light: it holds still and dies away (fire flickers; ice doesn't).
local function coldLight(ctx: Context, at: Vector3, range: number, brightness: number, seconds: number)
	afterglow(ctx, at, ctx.glow, range, brightness, seconds, true)
end

-- A six-armed frost flake etched into the dais at `at`: its arms grow out from the middle, each with a cross-tick,
-- hold, and fade over the last part of `seconds`.
local function flake(ctx: Context, at: Vector3, radius: number, seconds: number)
	local r = math.min(radius, DAIS_TOP - 0.1)
	local w = math.max(0.09 * ctx.scale, 0.14)
	local floor = at + UP * 0.1
	local turn = math.random() * math.pi
	local arms: { BasePart } = {}
	local ticks: { BasePart } = {}
	for i = 1, 6 do
		arms[i] = VfxKit.part(ctx.root, pale(ctx, 0.55), Vector3.new(w, 0.05, 0.1), CFrame.new(floor))
		ticks[i] = VfxKit.part(ctx.root, pale(ctx, 0.3), Vector3.new(0.1, 0.05, w), CFrame.new(floor))
	end
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local grow = 1 - (1 - math.min(alpha / 0.18, 1)) ^ 3
		local fade = math.clamp((alpha - 0.55) / 0.45, 0, 1)
		for i = 1, 6 do
			local angle = turn + i * math.pi / 3
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local length = math.max(r * grow, 0.05)
			local mid = floor + out * length / 2
			arms[i].Size = Vector3.new(w, 0.05, length)
			arms[i].CFrame = CFrame.lookAt(mid, mid + out)
			local cross = floor + out * length * 0.62
			ticks[i].Size = Vector3.new(math.max(length * 0.42, 0.05), 0.05, w)
			ticks[i].CFrame = CFrame.lookAt(cross, cross + out)
			arms[i].Transparency = 0.1 + 0.9 * fade
			ticks[i].Transparency = 0.2 + 0.8 * fade
		end
	end)
	local pieces = table.clone(arms)
	for _, tick in ticks do
		table.insert(pieces, tick)
	end
	retire(pieces, seconds + 0.05, false)
end

-- Ground frozen over: a disc of frost that pales to deep ice as it fades, with a flake etched in it.
local function rime(ctx: Context, at: Vector3, radius: number, seconds: number)
	pool(ctx, at, radius, seconds, { pale(ctx, 0.6), ctx.color, DEEP }, 0.35)
	flake(ctx, at, radius * 0.9, seconds)
end

-- Cold mist that rolls out low across the dais and sinks (smoke rises; this settles).
local function chill(ctx: Context, at: Vector3, count: number)
	haze(burst(ctx, CFrame.new(at + UP * 0.4), MIST, {
		count = ctx.count(count),
		speed = NumberRange.new(2, 4),
		size = 1.6,
		life = 1.6,
		texture = T.Smoke,
		glow = 0.25,
		spread = 85,
		drag = 2,
		accel = -UP * 1.5,
	}))
end

-- Diamond dust: glints of ice that hang in the air and drift down, turning as they catch the light.
local function dust(ctx: Context, at: Vector3, count: number)
	burst(ctx, CFrame.new(at), WHITE, {
		count = ctx.count(count),
		speed = NumberRange.new(1, 3),
		size = 0.2,
		life = 1.6,
		drag = 2,
		accel = -UP * 0.8,
		spin = 120,
		fade = ctx.glow,
	})
end

-- Ice spikes that erupt from the dais round `at`, leaning out, hold for `hold` seconds, then sink away.
local function spikes(ctx: Context, at: Vector3, count: number, length: number, reach: number, hold: number)
	local r = math.min(reach, DAIS_TOP - 0.2)
	local turn = math.random() * math.pi
	local k = length / VfxKit.MeshSizes.Shard.Z
	local pieces: { BasePart } = {}
	for i = 1, count do
		local angle = turn + i * math.pi * 2 / count
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local base = at + out * r
		local lean = (UP * 2.2 + out * 0.9).Unit
		local spike = VfxKit.mesh(
			ctx.root,
			"Shard",
			k,
			pale(ctx, (i % 2) * 0.35),
			CFrame.lookAt(base - UP * length * 0.6, base - UP * length * 0.6 + lean)
		)
		local up = base + lean * length * 0.3
		VfxKit.tween(spike, 0.14, { CFrame = CFrame.lookAt(up, up + lean) }, Enum.EasingStyle.Back)
		task.delay(0.14 + hold, function()
			local down = base - UP * length * 0.5
			VfxKit.tween(spike, 0.35, { Transparency = 1, CFrame = CFrame.lookAt(down, down + lean) })
		end)
		pieces[i] = spike
	end
	retire(pieces, 0.55 + hold, false)
end

-- Ice that bursts apart: shards tumble out from `at` and fade.
local function shatter(ctx: Context, at: Vector3, size: number, count: number, reach: number)
	local shards: { BasePart } = {}
	for i = 1, count do
		shards[i] =
			VfxKit.mesh(ctx.root, "Shard", (0.6 + (i % 3) * 0.25) * size, pale(ctx, (i % 2) * 0.45), CFrame.new(at))
	end
	scatter(at, shards, reach, 0.7)
	retire(shards, 0.75, false)
end

-- Which way the foes are from the target, across the arena (a ward stands facing them).
local function foeward(ctx: Context): Vector3
	local frame = ArenaView.castFrame(ctx.view, ctx.cue.toId)
	local look = if frame then frame.LookVector else ctx.to - LookKit.eye(ctx)
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zAxis
end

-- A shard of frost sent from the caster's hand to the target over `seconds`: a ward is sent, not thrown. Returns how
-- long until it arrives (0 when the caster wards themselves, so the ward forms at once).
local function send(ctx: Context, seconds: number): number
	if not ctx.cue.fromId or ctx.cue.fromId == ctx.cue.toId then
		return 0
	end
	local from = hand(ctx)
	local to = ctx.to
	if (to - from).Magnitude < 1 then
		return 0
	end
	local direction = (to - from).Unit
	local mote = VfxKit.mesh(ctx.root, "Shard", 0.7 * ctx.scale, pale(ctx, 0.5), CFrame.lookAt(from, from + direction))
	VfxKit.trail(mote, ctx.glow, 0.45 * ctx.scale, 0.22, ctx.color)
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local a = 1 - (1 - alpha) ^ 2
		local at = from:Lerp(to, a) + UP * math.sin(math.pi * a) * 1.4 * ctx.stage
		mote.CFrame = CFrame.lookAt(at, at + direction)
	end)
	task.delay(seconds, function()
		retire({ mote }, 0.3)
	end)
	return seconds
end

-- Crystals that close in round the hand in a ring as the rune is drawn, then flash: Glacier's charge.
local function converge(ctx: Context, at: Vector3, frame: CFrame, count: number, radius: number, draw: number)
	local pieces: { BasePart } = {}
	for i = 1, count do
		local angle = i * math.pi * 2 / count
		local offset = (frame.RightVector * math.cos(angle) + frame.UpVector * math.sin(angle)) * radius * ctx.scale
		local shard = VfxKit.mesh(ctx.root, "Shard", 0.8 * ctx.scale, ctx.glow, CFrame.lookAt(at + offset, at))
		shard.Transparency = 0.6
		VfxKit.tween(shard, draw, {
			CFrame = CFrame.lookAt(at + offset * 0.25, at),
			Transparency = 0.05,
		}, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		pieces[i] = shard
	end
	task.delay(draw, function()
		for _, shard in pieces do
			VfxKit.tween(shard, 0.15, { Transparency = 1 })
		end
		VfxKit.flash(ctx.root, at, ctx.glow, 1.3 * ctx.scale, 0.3, ctx.reduce)
	end)
	retire(pieces, draw + 0.2, false)
end

-- The cast every Glacier spell shares: frost motes gather into the hand, crystals close round it and a ring of frost
-- spreads on the caster's dais.
local function charge(ctx: Context, count: number)
	local at, frame = hand(ctx)
	local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
	gather(ctx, at, pale(ctx, 0.4), 6, draw)
	converge(ctx, at, frame, count, 2.4, draw)
	VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, ctx.scale, 3.5 * ctx.scale, draw + 0.3)
	burst(ctx, CFrame.new(at), pale(ctx, 0.5), {
		count = ctx.count(10),
		speed = NumberRange.new(0.5, 1.5),
		size = 1.2,
		life = 1,
		texture = T.Smoke,
		glow = 0.4,
	})
	return at, draw
end

-- Glacier: Frost Lance. A crystal spear spun out of gathering frost, trailing vapour, that impales and shatters into
-- a ring of spikes and leaves the dais frozen.
looks.FrostLance = {
	school = "Glacier",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			charge(ctx, 5)
		end,
		Projectile = function(ctx)
			local lance = VfxKit.mesh(ctx.root, "Lance", 0.95 * ctx.scale, pale(ctx, 0.35), CFrame.new(ctx.from))
			VfxKit.trail(lance, ctx.glow, 0.9 * ctx.scale, 0.25, ctx.color)
			local frost = stream(ctx, lance, pale(ctx, 0.6), 60, {
				count = 0,
				speed = NumberRange.new(0.2, 1),
				size = 0.3,
				life = 0.5,
			})
			local vapour = haze(stream(ctx, lance, MIST, 30, {
				count = 0,
				speed = NumberRange.new(0.2, 0.8),
				size = 0.9,
				life = 0.6,
				texture = T.Smoke,
				glow = 0.3,
				accel = -UP * 2,
			}))
			LookKit.light(lance, ctx.glow, 9 * ctx.scale, 2)
			-- Two splinters spiral round the spear.
			local splinters: { BasePart } = {}
			for k = 1, 2 do
				splinters[k] = VfxKit.mesh(ctx.root, "Shard", 0.45 * ctx.scale, WHITE, CFrame.new(ctx.from))
				VfxKit.trail(splinters[k], ctx.glow, 0.2 * ctx.scale, 0.18, ctx.color)
			end
			fly(ctx, 0.3, function(frame, alpha)
				local spin = if ctx.reduce then 0 else alpha * 9
				lance.CFrame = frame * CFrame.Angles(0, 0, spin)
				for k, splinter in splinters do
					local around = (if ctx.reduce then 0 else alpha * 16) + k * math.pi
					splinter.CFrame = frame
						* CFrame.Angles(0, 0, around)
						* CFrame.new(0, 0.7 * ctx.scale, 0.6 * ctx.scale)
				end
			end, "accelerate")
			task.delay(ctx.cue.duration, function()
				frost.Enabled = false
				vapour.Enabled = false
				retire({ lance, splinters[1], splinters[2] }, 0.4)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.to, 1.1)
			VfxKit.flash(ctx.root, ctx.to, pale(ctx, 0.4), 2.4 * s, 0.3, ctx.reduce)
			VfxKit.ring(ctx.root, facing(ctx, ctx.to), pale(ctx, 0.5), 0.3 * s, 2.4 * s, 0.22)
			shatter(ctx, ctx.to, s, 8 + math.floor(3 * ctx.power), 5 * s)
			spikes(ctx, ctx.ground, 5, 2 * s, 1.8 * s, 0.4)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.glow, 1, 6.5 * s, 0.5)
			burst(ctx, CFrame.new(ctx.to), pale(ctx, 0.7), {
				count = ctx.count(math.floor(24 * ctx.power)),
				speed = NumberRange.new(10, 18),
				size = 0.3,
				life = 0.6,
				drag = 3,
				accel = -UP * 10,
			})
			rime(ctx, ctx.ground, 2.4 * s, 2.2)
			chill(ctx, ctx.ground, 6)
			dust(ctx, ctx.to, 14)
			coldLight(ctx, ctx.to, 14 * s, 2.5, 1.6)
			VfxKit.shake(0.22 * ctx.power, 0.3, ctx.reduce)
		end,
	},
}

local LEAN = math.rad(11) -- Crystal Barrier's panes lean in at the top

-- Glacier: Crystal Barrier. A shard of frost is sent to the ally; six crystal panes fly in round them and lock into a
-- hexagonal ward with bright edges, chime, and melt into the shield's bubble.
looks.CrystalBarrier = {
	school = "Glacier",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			charge(ctx, 6)
		end,
		Shield = function(ctx)
			local wait = send(ctx, 0.22)
			local h = stature(ctx) * 1.55
			local radius = math.min(2.3, DAIS_TOP - 0.3)
			local middle = ctx.ground + UP * h * 0.5
			local width = radius -- a regular hexagon's side is its radius
			local apothem = radius * math.cos(math.pi / 6)
			local turn = math.random() * math.pi
			local panes: { BasePart } = {}
			local edges: { BasePart } = {}
			for i = 1, 6 do
				local angle = turn + i * math.pi / 3
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				-- Each pane leans in at the top, so the ward is a cut crystal, not a box (seen in Studio).
				local home = CFrame.lookAt(middle + out * apothem, middle + out * (apothem + 1))
					* CFrame.Angles(LEAN, 0, 0)
				local start = CFrame.lookAt(middle + out * apothem * 2.6 + UP * 1.5, middle + out * apothem * 3.6)
					* CFrame.Angles(0.6, 0.8 * (i % 2 - 0.5), 0)
				local pane = VfxKit.part(ctx.root, ctx.glow:Lerp(ctx.color, 0.55), Vector3.new(width, h, 0.08), start)
				pane.Transparency = 1
				panes[i] = pane
				local corner = angle + math.pi / 6
				local post = middle + Vector3.new(math.cos(corner), 0, math.sin(corner)) * radius
				local cornerOut = Vector3.new(math.cos(corner), 0, math.sin(corner))
				local edge = VfxKit.part(
					ctx.root,
					pale(ctx, 0.6),
					Vector3.new(0.14, 0.05, 0.14),
					CFrame.lookAt(post, post + cornerOut) * CFrame.Angles(LEAN, 0, 0)
				)
				edge.Transparency = 1
				edges[i] = edge
				task.delay(wait + (i - 1) * 0.025, function()
					pane.Transparency = 0.7
					VfxKit.tween(pane, 0.22, { CFrame = home, Transparency = 0.62 }, Enum.EasingStyle.Back)
				end)
				task.delay(wait + 0.26, function()
					edge.Transparency = 0.15
					VfxKit.tween(edge, 0.15, { Size = Vector3.new(0.14, h, 0.14) }, Enum.EasingStyle.Quart)
				end)
			end
			task.delay(wait + 0.3, function()
				VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 1.6)
				VfxKit.flash(ctx.root, middle, pale(ctx, 0.5), h * 0.7, 0.3, ctx.reduce)
				VfxKit.ring(ctx.root, CFrame.new(middle), pale(ctx, 0.4), radius, radius * 1.9, 0.35)
				dust(ctx, middle, 16)
			end)
			task.delay(wait + 0.75, function()
				for _, piece in panes do
					VfxKit.tween(piece, 0.35, { Transparency = 1, Size = piece.Size * Vector3.new(0.8, 0.9, 1) })
				end
				for _, piece in edges do
					VfxKit.tween(piece, 0.3, { Transparency = 1 })
				end
			end)
			local pieces = table.clone(panes)
			for _, edge in edges do
				table.insert(pieces, edge)
			end
			retire(pieces, wait + 1.15, false)
			rime(ctx, ctx.ground, DAIS_TOP, 1.8)
			chill(ctx, ctx.ground, 4)
			coldLight(ctx, middle, 12, 2, 1.3)
		end,
	},
}

-- Glacier: Hailstorm. Frost is flung skyward and a hail cloud gathers over the enemy row; hail hammers each enemy in
-- turn, bounces off and lies on the frozen dais.
local CLOUD_HEIGHT = 9 -- above the enemies' aim points: in view of the battle camera

-- Where the cloud hangs: over the target's whole side, as wide as the row.
local function cloudOver(ctx: Context): (CFrame, number)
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
	local middle = if count > 0 then sum / count else ctx.to
	local sky = middle + UP * CLOUD_HEIGHT
	local toward = Vector3.new(ctx.from.X - sky.X, 0, ctx.from.Z - sky.Z)
	local frame = if toward.Magnitude > 1e-3 then CFrame.lookAt(sky, sky + toward) else CFrame.new(sky)
	return frame, math.max((high - low).Magnitude + 8, 10)
end

looks.Hailstorm = {
	school = "Glacier",
	life = 3.8,
	beats = {
		Rune = function(ctx)
			local at, draw = charge(ctx, 6)
			-- Frost flung up from the hand, then the cloud gathers and stays through every strike.
			task.delay(draw * 0.35, function()
				burst(ctx, CFrame.new(at), pale(ctx, 0.5), {
					count = ctx.count(18),
					speed = NumberRange.new(16, 24),
					size = 0.3,
					life = 0.6,
					spread = 12,
				})
			end)
			local frame, width = cloudOver(ctx)
			local holder = VfxKit.part(ctx.root, STORM, Vector3.new(width, 1.5, 5), frame)
			holder.Transparency = 1
			local cloud = particles(ctx, holder, STORM, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 2.6,
				life = 2.4,
				texture = T.Smoke,
				glow = 0,
				drag = 1,
			})
			-- Puffs that swell and hold, not shrink like sparks, and solid enough to read against the sky (seen in
			-- Studio: a sparks-style cloud was a few faint wisps).
			local puff = 2.6 * ctx.scale
			cloud.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, puff * 0.6),
				NumberSequenceKeypoint.new(0.4, puff),
				NumberSequenceKeypoint.new(1, puff * 1.15),
			})
			cloud.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.2, 0.2),
				NumberSequenceKeypoint.new(0.7, 0.3),
				NumberSequenceKeypoint.new(1, 1),
			})
			cloud.Rate = ctx.count(14)
			local glitter = particles(ctx, holder, WHITE, {
				count = 0,
				speed = NumberRange.new(0.2, 0.6),
				size = 0.16,
				life = 0.8,
				fade = ctx.glow,
			})
			glitter.Rate = ctx.count(14)
			local light = LookKit.light(holder, ctx.glow, 30, 0)
			task.delay(draw * 0.3, function()
				cloud:Emit(ctx.count(12))
				cloud.Enabled = true
				glitter.Enabled = true
				VfxKit.tween(light, 0.5, { Brightness = 1.2 })
			end)
			task.delay(math.max(draw, 0.25) + 1.9, function()
				cloud.Enabled = false
				glitter.Enabled = false
				VfxKit.tween(light, 1, { Brightness = 0 })
			end)
		end,
		Strike = function(ctx)
			local rng = Random.new()
			local n = ctx.count(9)
			local sky = ctx.to + UP * CLOUD_HEIGHT
			local stones: { BasePart } = {}
			for i = 1, n do
				local wait = 0.12 * (i - 1) / n
				local spread = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * 1.6
				local land = if i % 3 == 0
					then ctx.to + spread * 0.4
					else ctx.ground + spread * math.min(1.2, DAIS_TOP / 1.6) + UP * 0.2
				local start = sky + spread * 1.4
				local stone =
					VfxKit.mesh(ctx.root, "Shard", 0.85 * ctx.stage, pale(ctx, 0.4), CFrame.lookAt(start, land))
				stone.Transparency = 1
				VfxKit.trail(stone, pale(ctx, 0.3), 0.35 * ctx.stage, 0.14, ctx.color)
				stones[i] = stone
				task.delay(wait, function()
					stone.Transparency = 0
					VfxKit.tween(
						stone,
						math.max(ctx.cue.duration - wait, 0.1),
						{ CFrame = CFrame.lookAt(land, land + (land - start).Unit) },
						Enum.EasingStyle.Quad,
						Enum.EasingDirection.In
					)
				end)
			end
			task.delay(ctx.cue.duration, function()
				retire(stones, 0.2)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.to, 1.25)
			VfxKit.flash(ctx.root, ctx.to, pale(ctx, 0.5), 1.8 * s, 0.25, ctx.reduce)
			shatter(ctx, ctx.to, 0.55 * s, 6, 3.5 * s)
			-- Hail bounces off the dais...
			burst(ctx, CFrame.new(ctx.ground + UP * 0.3), WHITE, {
				count = ctx.count(18),
				speed = NumberRange.new(6, 11),
				size = 0.22,
				life = 0.7,
				spread = 60,
				accel = -UP * 30,
				fade = ctx.glow,
			})
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.glow, 1, 5 * s, 0.4)
			-- ...and the stones that landed lie there, melting.
			local rng = Random.new()
			local lying: { BasePart } = {}
			for i = 1, if ctx.reduce then 2 else 5 do
				local spot = ctx.ground
					+ Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * (DAIS_TOP - 0.6)
					+ UP * 0.15
				local stone = VfxKit.mesh(
					ctx.root,
					"Shard",
					0.45 * ctx.stage,
					pale(ctx, 0.6),
					CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
				)
				VfxKit.tween(stone, 1.4, { Transparency = 1, Size = stone.Size * 0.6 }, Enum.EasingStyle.Quad)
				lying[i] = stone
			end
			retire(lying, 1.45, false)
			rime(ctx, ctx.ground, 2.4 * s, 2.4)
			chill(ctx, ctx.ground, 5)
			dust(ctx, ctx.to, 10)
			coldLight(ctx, ctx.to, 12 * s, 2, 1.3)
			VfxKit.shake(0.15 * ctx.power, 0.25, ctx.reduce)
		end,
	},
}

-- Glacier: Glacial Bastion. The caster stamps frost into their dais; for each ally, frost races along the floor to
-- them and crystal pillars burst up round their dais like battlements, ringed with light.
looks.GlacialBastion = {
	school = "Glacier",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local _, draw = charge(ctx, 6)
			task.delay(draw, function()
				VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.ground, 1.5)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), pale(ctx, 0.3), 1, 7 * ctx.stage, 0.5)
				spikes(ctx, ctx.ground, 6, 1.6 * ctx.stage, DAIS_TOP - 0.3, 0.3)
				rime(ctx, ctx.ground, DAIS_TOP, 1.6)
				chill(ctx, ctx.ground, 5)
			end)
		end,
		Shield = function(ctx)
			-- Frost races along the floor from the caster's dais to this ally's.
			local wait = 0
			local home = if ctx.cue.fromId and ctx.cue.fromId ~= ctx.cue.toId
				then ArenaView.groundPoint(ctx.view, ctx.cue.fromId)
				else nil
			if home and (home - ctx.ground).Magnitude > DAIS_TOP * 2 then
				local steps = if ctx.reduce then 3 else 6
				local trail: { BasePart } = {}
				for i = 1, steps do
					local at = home:Lerp(ctx.ground, i / (steps + 1))
					local spike = VfxKit.mesh(
						ctx.root,
						"Shard",
						0.9 * ctx.stage,
						pale(ctx, (i % 2) * 0.4),
						CFrame.lookAt(at - UP * 0.8, at + UP)
					)
					spike.Transparency = 1
					trail[i] = spike
					task.delay(0.035 * i, function()
						spike.Transparency = 0.1
						VfxKit.tween(spike, 0.1, { CFrame = CFrame.lookAt(at + UP * 0.3, at + UP * 2) })
						task.delay(0.2, function()
							VfxKit.tween(
								spike,
								0.25,
								{ Transparency = 1, CFrame = CFrame.lookAt(at - UP * 0.6, at + UP) }
							)
						end)
					end)
				end
				retire(trail, 0.035 * steps + 0.5, false)
				wait = 0.035 * steps
			end
			-- Pillars burst up round the dais and lean in, then sink.
			local h = stature(ctx)
			local length = h * 1.5
			local k = length / VfxKit.MeshSizes.Lance.Z
			local radius = DAIS_TOP - 0.45
			local turn = math.random() * math.pi
			local pillars: { BasePart } = {}
			for i = 1, 6 do
				local angle = turn + i * math.pi / 3
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local base = ctx.ground + out * radius
				local lean = (UP * 6 - out).Unit
				local below = base - UP * length * 0.55
				local pillar = VfxKit.mesh(
					ctx.root,
					"Lance",
					k,
					if i % 2 == 0 then ctx.glow:Lerp(ctx.color, 0.45) else pale(ctx, 0.2),
					CFrame.lookAt(below, below + lean)
				)
				pillar.Transparency = 1
				pillars[i] = pillar
				local stand = base + lean * length * 0.42
				task.delay(wait + (i - 1) * 0.03, function()
					pillar.Transparency = 0.15
					VfxKit.tween(pillar, 0.24, { CFrame = CFrame.lookAt(stand, stand + lean) }, Enum.EasingStyle.Back)
				end)
				task.delay(wait + 0.85, function()
					VfxKit.tween(
						pillar,
						0.35,
						{ CFrame = CFrame.lookAt(below, below + lean), Transparency = 1 },
						Enum.EasingStyle.Quad,
						Enum.EasingDirection.In
					)
				end)
			end
			retire(pillars, wait + 1.25, false)
			task.delay(wait + 0.25, function()
				VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.ground, 1.6)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), pale(ctx, 0.5), radius, radius + 1.5, 0.4)
				VfxKit.flash(ctx.root, ctx.ground + UP * h * 0.6, pale(ctx, 0.4), h * 0.8, 0.35, ctx.reduce)
				climb(ctx, ctx.ground + UP * 0.2, ctx.glow, radius, h * 1.6, 0.55)
				dust(ctx, ctx.to, 14)
			end)
			rime(ctx, ctx.ground, DAIS_TOP, 2.2)
			chill(ctx, ctx.ground, 5)
			coldLight(ctx, ctx.to, 14, 2.2, 1.5)
		end,
	},
}

-- Glacier: Rime Shackle. A chain of frost links lashes out behind a crystal hook, then three rings of ice clamp
-- round the enemy and grind tight before its freeze takes hold.
local CHAIN_GAP = 0.045 -- how far (of the flight) each link trails the one before

looks.RimeShackle = {
	school = "Glacier",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw = charge(ctx, 4)
			-- Three links orbit the hand, interlocked.
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local links: { BasePart } = {}
			for k = 1, 3 do
				local link = VfxKit.mesh(ctx.root, "Ring", 0.45 * ctx.scale / unit, pale(ctx, 0.3), CFrame.new(at))
				link.Size *= Vector3.new(0.6, 3, 1)
				links[k] = link
			end
			VfxKit.animate(ctx.root, draw, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 8
				for k, link in links do
					link.CFrame = CFrame.new(at) * CFrame.Angles(spin + k * 2.1, spin * 0.6 + k, k * math.pi / 3)
				end
			end)
			task.delay(draw, function()
				for _, link in links do
					VfxKit.tween(link, 0.15, { Transparency = 1, Size = link.Size * 0.4 })
				end
			end)
			retire(links, draw + 0.2, false)
		end,
		Projectile = function(ctx)
			local from, to = ctx.from, ctx.to
			local arc = 1.6 * ctx.stage
			local function path(u: number): Vector3
				return from:Lerp(to, u) + UP * math.sin(math.pi * u) * arc
			end
			local fallback = (to - from).Unit
			local hook = VfxKit.mesh(ctx.root, "Shard", 1.1 * ctx.scale, pale(ctx, 0.5), CFrame.new(from))
			VfxKit.trail(hook, ctx.glow, 0.5 * ctx.scale, 0.2, ctx.color)
			local frost = stream(ctx, hook, pale(ctx, 0.6), 40, {
				count = 0,
				speed = NumberRange.new(0.2, 1),
				size = 0.25,
				life = 0.45,
			})
			LookKit.light(hook, ctx.glow, 9 * ctx.scale, 2)
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local links: { BasePart } = {}
			for i = 1, 8 do
				local link = VfxKit.mesh(
					ctx.root,
					"Ring",
					0.5 * ctx.scale / unit,
					if i % 2 == 0 then ctx.glow:Lerp(ctx.color, 0.5) else pale(ctx, 0.3),
					CFrame.new(from)
				)
				link.Size *= Vector3.new(0.6, 5, 1)
				link.Transparency = 0.1 + 0.04 * i
				links[i] = link
			end
			VfxKit.animate(ctx.root, ctx.cue.duration, function(alpha)
				local t = alpha * alpha * 0.4 + alpha * 0.6 + #links * CHAIN_GAP * alpha
				hook.CFrame = LookKit.along(path, math.clamp(t, 0, 1), fallback)
				for i, link in links do
					local u = t - i * CHAIN_GAP
					link.CFrame = LookKit.along(path, math.clamp(u, 0, 1), fallback)
						* CFrame.Angles(0, 0, if i % 2 == 0 then math.pi / 2 else 0)
					if u > 1 then
						link.Transparency = 1
					end
				end
				if t > 1 then
					hook.Transparency = 1
				end
			end)
			task.delay(ctx.cue.duration, function()
				frost.Enabled = false
				local pieces = table.clone(links)
				table.insert(pieces, hook)
				retire(pieces, 0.3)
			end)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			local h = stature(ctx)
			VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.to, 0.9)
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local wide, tight = 3.2 * h / 3, 1.6 * h / 3
			local shackles: { BasePart } = {}
			for k = 1, 3 do
				local at = ctx.to + UP * h * (k - 2) * 0.38
				local tilt = CFrame.Angles(math.rad(if k == 2 then -12 else 10), k * 1.3, 0)
				local ring = VfxKit.mesh(
					ctx.root,
					"Ring",
					wide / unit,
					if k == 2 then ctx.glow:Lerp(ctx.color, 0.5) else pale(ctx, 0.3),
					CFrame.new(at) * tilt
				)
				ring.Size *= Vector3.new(1, 7, 1)
				ring.Transparency = 0.1
				shackles[k] = ring
				VfxKit.tween(
					ring,
					0.16,
					{ Size = VfxKit.MeshSizes.Ring * (tight / unit) * Vector3.new(1, 7, 1) },
					Enum.EasingStyle.Back
				)
				local spin = (if k % 2 == 0 then -1 else 1) * 2.5
				VfxKit.animate(ctx.root, 0.75, function(alpha)
					local turn = if ctx.reduce then 0 else alpha * spin
					ring.CFrame = CFrame.new(at) * CFrame.Angles(0, turn, 0) * tilt
				end)
			end
			task.delay(0.16, function()
				VfxKit.flash(ctx.root, ctx.to, pale(ctx, 0.4), 1.6 * s, 0.25, ctx.reduce)
				burst(ctx, CFrame.new(ctx.to), pale(ctx, 0.6), {
					count = ctx.count(math.floor(8 * ctx.power)),
					speed = NumberRange.new(8, 14),
					size = 0.28,
					life = 0.5,
					drag = 4,
				})
				VfxKit.shake(0.2 * ctx.power, 0.25, ctx.reduce)
			end)
			task.delay(0.62, function()
				for _, ring in shackles do
					VfxKit.tween(ring, 0.3, { Transparency = 1, Color = WHITE })
				end
			end)
			retire(shackles, 0.95, false)
			rime(ctx, ctx.ground, 2.2 * s, 2.2)
			chill(ctx, ctx.ground, 5)
			dust(ctx, ctx.to, 12)
			coldLight(ctx, ctx.to, 12 * s, 2.2, 1.5)
		end,
	},
}

-- Glacier: Frozen Guard. A crystal crest drops in front of the ally and slams into the dais facing the foes, a
-- snowflake on its face; a beacon of cold light climbs from them to call the enemies' attention.
looks.FrozenGuard = {
	school = "Glacier",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			charge(ctx, 6)
		end,
		Shield = function(ctx)
			local wait = send(ctx, 0.2)
			local h = stature(ctx)
			local dir = foeward(ctx)
			local foot = ctx.ground + dir * (DAIS_TOP - 0.5)
			local middle = foot + UP * h * 0.8
			local radius = h * 0.65
			local drop = UP * 3
			local face = CFrame.lookAt(middle, middle + dir) * CFrame.Angles(math.rad(90), 0, 0)
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local pieces: { BasePart } = {}
			local homes: { CFrame } = {}
			local rim = VfxKit.mesh(ctx.root, "Ring", radius / unit, pale(ctx, 0.3), face)
			rim.Size *= Vector3.new(1, 5, 1)
			table.insert(pieces, rim)
			local disc = VfxKit.part(
				ctx.root,
				ctx.glow,
				Vector3.new(0.08, radius * 2, radius * 2),
				CFrame.fromMatrix(middle, dir, UP),
				Enum.PartType.Cylinder
			)
			table.insert(pieces, disc)
			for i = 1, 6 do
				local angle = i * math.pi / 3
				local v = face:VectorToWorldSpace(Vector3.new(math.cos(angle), 0, math.sin(angle)))
				local mid = middle + v * radius * 0.45 + dir * 0.06
				local spoke =
					VfxKit.part(ctx.root, WHITE, Vector3.new(0.14, 0.14, radius * 0.85), CFrame.lookAt(mid, mid + v))
				table.insert(pieces, spoke)
			end
			local gem = VfxKit.part(
				ctx.root,
				WHITE,
				Vector3.one * radius * 0.3,
				CFrame.new(middle + dir * 0.1),
				Enum.PartType.Ball
			)
			table.insert(pieces, gem)
			for i, piece in pieces do
				homes[i] = piece.CFrame
				piece.CFrame += drop
				piece.Transparency = 1
			end
			local shown = { rim = 0.05, disc = 0.65, spoke = 0.1, gem = 0 }
			task.delay(wait, function()
				for i, piece in pieces do
					piece.Transparency = if piece == rim
						then shown.rim
						elseif piece == disc then shown.disc
						elseif piece == gem then shown.gem
						else shown.spoke
					VfxKit.tween(piece, 0.18, { CFrame = homes[i] }, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
				end
			end)
			-- The slam: frost cracks out from the crest's foot, and the beacon climbs.
			task.delay(wait + 0.18, function()
				VfxKit.sound(ctx.root, "SfxFrostShatter", foot, 1.3)
				VfxKit.ring(ctx.root, CFrame.new(foot + UP * 0.2), pale(ctx, 0.4), 0.5, 3.5 * ctx.stage, 0.35)
				spikes(ctx, foot, 3, 1.2 * ctx.stage, 0.6, 0.35)
				chill(ctx, foot, 5)
				VfxKit.shake(0.12 * ctx.power, 0.2, ctx.reduce)
				climb(ctx, ctx.ground + UP * 0.2, ctx.glow, 2.4, h * 2.6, 0.6)
				task.delay(0.12, function()
					climb(ctx, ctx.ground + UP * 0.2, pale(ctx, 0.5), 2, h * 2.2, 0.6)
				end)
				local column = VfxKit.part(
					ctx.root,
					ctx.glow,
					Vector3.new(h * 3, 0.7, 0.7),
					CFrame.new(ctx.ground + UP * h * 1.5) * FLAT,
					Enum.PartType.Cylinder
				)
				column.Transparency = 0.6
				VfxKit.tween(column, 0.55, { Size = Vector3.new(h * 3.6, 2.2, 2.2), Transparency = 1 })
				retire({ column }, 0.6, false)
				dust(ctx, middle, 12)
			end)
			task.delay(wait + 0.85, function()
				for _, piece in pieces do
					VfxKit.tween(piece, 0.35, { Transparency = 1 })
				end
			end)
			retire(pieces, wait + 1.25, false)
			rime(ctx, ctx.ground, DAIS_TOP, 2)
			coldLight(ctx, middle, 12, 2.2, 1.4)
		end,
	},
}

-- Glacier: Mirror Ice. A sheet of mirror ice spreads from a point in front of the ally, facing the foes, framed in
-- light; a gleam sweeps across it, and it fades as the mirror's own panes rise.
looks.MirrorIce = {
	school = "Glacier",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			charge(ctx, 4)
		end,
		Shield = function(ctx)
			local wait = send(ctx, 0.2)
			local h = stature(ctx)
			local dir = foeward(ctx)
			local middle = ctx.ground + dir * (DAIS_TOP - 1) + UP * h * 0.85
			local frame = CFrame.lookAt(middle, middle + dir)
			local width, height = h * 1.3, h * 1.75
			local pane = VfxKit.part(ctx.root, ctx.glow, Vector3.new(0.1, 0.1, 0.08), frame)
			pane.Material = Enum.Material.Glass
			pane.Reflectance = 0.35
			pane.Transparency = 1
			local bars: { BasePart } = {}
			for i = 1, 4 do
				bars[i] = VfxKit.part(ctx.root, pale(ctx, 0.5), Vector3.new(0.1, 0.1, 0.1), frame)
				bars[i].Transparency = 1
			end
			local function place(k: number)
				local w, v = math.max(width * k, 0.1), math.max(height * k, 0.1)
				pane.Size = Vector3.new(w, v, 0.08)
				bars[1].Size, bars[1].CFrame = Vector3.new(w + 0.16, 0.16, 0.16), frame * CFrame.new(0, v / 2, 0)
				bars[2].Size, bars[2].CFrame = Vector3.new(w + 0.16, 0.16, 0.16), frame * CFrame.new(0, -v / 2, 0)
				bars[3].Size, bars[3].CFrame = Vector3.new(0.16, v, 0.16), frame * CFrame.new(w / 2, 0, 0)
				bars[4].Size, bars[4].CFrame = Vector3.new(0.16, v, 0.16), frame * CFrame.new(-w / 2, 0, 0)
			end
			place(0.05)
			task.delay(wait, function()
				pane.Transparency = 0.3
				for _, bar in bars do
					bar.Transparency = 0.1
				end
				VfxKit.animate(ctx.root, 0.25, function(alpha)
					place(1 - (1 - alpha) ^ 4)
				end)
				burst(ctx, CFrame.new(middle), WHITE, {
					count = ctx.count(14),
					speed = NumberRange.new(3, 6),
					size = 0.2,
					life = 0.5,
					drag = 4,
					fade = ctx.glow,
				})
			end)
			-- The gleam: a bright band sweeps across the glass.
			local gleam = VfxKit.part(ctx.root, WHITE, Vector3.new(0.22, height * 1.05, 0.1), frame)
			gleam.Transparency = 1
			task.delay(wait + 0.3, function()
				VfxKit.sound(ctx.root, "SfxBloom", middle, 1.8)
				VfxKit.animate(ctx.root, 0.3, function(alpha)
					local x = (alpha - 0.5) * width
					gleam.CFrame = frame * CFrame.new(x, 0, -0.08) * CFrame.Angles(0, 0, math.rad(-20))
					gleam.Transparency = 0.15 + 0.85 * math.abs(2 * alpha - 1) ^ 3
				end)
				burst(ctx, CFrame.new(middle + frame.RightVector * width * 0.45 + UP * height * 0.45), WHITE, {
					count = ctx.count(8),
					speed = NumberRange.new(2, 5),
					size = 0.35,
					life = 0.4,
					fade = ctx.glow,
				})
			end)
			task.delay(wait + 0.85, function()
				VfxKit.tween(pane, 0.35, { Transparency = 1 })
				for _, bar in bars do
					VfxKit.tween(bar, 0.3, { Transparency = 1 })
				end
				gleam.Transparency = 1
			end)
			local pieces = table.clone(bars)
			table.insert(pieces, pane)
			table.insert(pieces, gleam)
			retire(pieces, wait + 1.25, false)
			rime(ctx, ctx.ground, DAIS_TOP - 0.5, 1.8)
			dust(ctx, middle, 10)
			coldLight(ctx, middle, 12, 2, 1.3)
		end,
	},
}

-- Glacier: Winter's Grace. Gentle where the others are hard: snow drifts down on the ally from a pale cloud and rings
-- of cool frost climb round them. Where burns or a hex cling to them, the frost washes down over them and the flames
-- go out in a puff of steam.
looks.WintersGrace = {
	school = "Glacier",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at = charge(ctx, 5)
			dust(ctx, at, 10)
		end,
		Shield = function(ctx)
			local wait = send(ctx, 0.25)
			local h = stature(ctx)
			local over = ctx.ground + UP * h * 1.8
			haze(burst(ctx, CFrame.new(over), MIST, {
				count = ctx.count(6),
				speed = NumberRange.new(0.3, 1),
				size = 1.6,
				life = 1.6,
				texture = T.Smoke,
				glow = 0.3,
				drag = 1,
			}))
			-- Snow falls from across the cloud (seen in Studio: drifting every way, it hung in a clump overhead).
			local holder = VfxKit.part(ctx.root, WHITE, Vector3.new(DAIS_TOP * 2, 0.2, DAIS_TOP * 2), CFrame.new(over))
			holder.Transparency = 1
			local snow = particles(ctx, holder, WHITE, {
				count = 0,
				speed = NumberRange.new(1, 2),
				size = 0.22,
				life = 1.3,
				spread = 25,
				drag = 0.5,
				accel = -UP * 2,
				spin = 60,
				fade = ctx.glow,
			})
			snow.EmissionDirection = Enum.NormalId.Bottom
			snow.Rate = ctx.count(36)
			snow.Enabled = true
			task.delay(1, function()
				snow.Enabled = false
			end)
			local veil =
				VfxKit.part(ctx.root, pale(ctx, 0.5), Vector3.one * h * 1.4, CFrame.new(ctx.to), Enum.PartType.Ball)
			veil.Transparency = 1
			task.delay(wait, function()
				VfxKit.tween(veil, 0.3, { Transparency = 0.82, Size = Vector3.one * h * 1.7 })
				task.delay(0.35, function()
					VfxKit.tween(veil, 0.5, { Transparency = 1, Size = Vector3.one * h * 1.9 })
				end)
				climb(ctx, ctx.ground + UP * 0.2, pale(ctx, 0.4), 2.4, h * 1.8, 0.9)
				task.delay(0.2, function()
					climb(ctx, ctx.ground + UP * 0.2, ctx.glow, 2, h * 1.5, 0.9)
				end)
				VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 1.4)
			end)
			retire({ veil }, wait + 0.9, false)
			rime(ctx, ctx.ground, DAIS_TOP, 2.2)
			coldLight(ctx, ctx.to, 12, 1.6, 1.6)
		end,
		Status = function(ctx)
			-- The cleanse: frost washes down over the ally and their burns go out in steam.
			local h = stature(ctx)
			local unit = VfxKit.MeshSizes.Ring.X / 2
			local wash =
				VfxKit.mesh(ctx.root, "Ring", 1.9 / unit, pale(ctx, 0.5), CFrame.new(ctx.ground + UP * h * 1.9))
			wash.Size *= Vector3.new(1, 3, 1)
			wash.Transparency = 0.1
			VfxKit.tween(wash, 0.45, { CFrame = CFrame.new(ctx.ground + UP * 0.25), Transparency = 0.5 })
			task.delay(0.45, function()
				VfxKit.tween(wash, 0.25, { Transparency = 1, Size = wash.Size * 1.5 })
			end)
			local flames: { BasePart } = {}
			for i = 1, 3 do
				local angle = i * math.pi * 2 / 3 + 0.5
				local at = ctx.to + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 0.9 - UP * h * 0.15
				local flame = VfxKit.mesh(ctx.root, "Flame", 0.5 * ctx.stage, EMBER, CFrame.new(at))
				flame.Transparency = 0.1
				-- The burn flares as the frost reaches it, then goes out (seen in Studio: going out at once, it was white
				-- before it read as fire).
				VfxKit.tween(flame, 0.18, { Size = flame.Size * 1.25 })
				task.delay(0.2, function()
					VfxKit.tween(flame, 0.3, {
						Size = flame.Size * 0.1,
						Color = STEAM,
						Transparency = 1,
					}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end)
				flames[i] = flame
			end
			retire(flames, 0.55, false)
			task.delay(0.2, function()
				haze(burst(ctx, CFrame.new(ctx.to), STEAM, {
					count = ctx.count(10),
					speed = NumberRange.new(4, 8),
					size = 1.3,
					life = 1.2,
					texture = T.Smoke,
					glow = 0.2,
					spread = 45,
					drag = 3,
					accel = UP * 2,
				}))
			end)
			retire({ wash }, 0.75, false)
			dust(ctx, ctx.to, 12)
		end,
	},
}

return looks
