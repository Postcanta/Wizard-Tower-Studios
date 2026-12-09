--!strict
-- A batch 7: the team-up reactions' own looks, and a boss's phase surge. Owner: A.
-- A reaction is two schools meeting (ReactionConfig), so each look blends both: the school whose spell set it off
-- (`school`, ctx.color) acts on what the other left behind (`setup`). They play on the reaction's Status beat, on
-- its target, with the damage or shield it brings (EffectPlan). BossSurge plays when a boss enters a phase, in that
-- phase's school (TelegraphArt.phaseSchool).

local ArenaView = require("./ArenaView")
local LookKit = require("./LookKit")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local TelegraphArt = require("@game/ReplicatedStorage/Shared/Art/TelegraphArt")
local VfxKit = require("./VfxKit")

type Context = LookKit.Context
type Look = LookKit.Look

local UP, WHITE = LookKit.UP, LookKit.WHITE
local retire, hit = LookKit.retire, LookKit.hit
local Textures = VfxKit.Textures

local looks: { [string]: Look } = {}

local function colors(school: string): (Color3, Color3)
	local main = Palette.color(school)
	return main, Palette.color(school .. "Glow")
end

-- Pieces round `at` in a ring, tips pointing in.
local function ringOf(
	ctx: Context,
	name: string,
	count: number,
	at: Vector3,
	radius: number,
	size: number,
	tint: Color3
)
	local pieces: { BasePart } = {}
	for i = 1, count do
		local angle = (i / count) * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0.25 * math.sin(i * 1.7), math.sin(angle))
		local piece = VfxKit.mesh(ctx.root, name, size, tint, CFrame.lookAt(at + out * radius, at))
		pieces[i] = piece
	end
	return pieces
end

local function embers(ctx: Context, at: Vector3, tint: Color3, count: number, fade: Color3?)
	LookKit.burst(ctx, CFrame.new(at), tint, {
		count = ctx.count(count),
		speed = NumberRange.new(2, 5),
		size = 0.18,
		life = 0.9,
		texture = Textures.Fire,
		spread = 180,
		drag = 2,
		accel = UP * 2,
		fade = fade,
	})
end

local function steam(ctx: Context, at: Vector3, tint: Color3, count: number)
	LookKit.haze(LookKit.burst(ctx, CFrame.new(at), tint, {
		count = ctx.count(count),
		speed = NumberRange.new(0.8, 2),
		size = 1.1,
		life = 1.4,
		texture = Textures.Smoke,
		spread = 70,
		drag = 1,
		accel = UP * 1.5,
		glow = 0,
	}))
end

-- Ember + Glacier: Thermal Shatter. Frost clamps down on the flames, then the ice explodes in a burst of fire and
-- steam: shards fly, embers scatter, the ground ring turns from frost to flame.
looks.ReactionThermalShatter = {
	school = "Glacier",
	life = 2,
	beats = {
		Status = function(ctx)
			local s = hit(ctx)
			local ember, emberGlow = colors("Ember")
			VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.to, 0.9)
			local shards = ringOf(ctx, "Shard", 7, ctx.to, 1.7 * s, 1.2 * ctx.scale, ctx.glow)
			for _, shard in shards do
				shard.Material = Enum.Material.Glass
				shard.Transparency = 0.15
				VfxKit.tween(shard, 0.18, { CFrame = shard.CFrame + shard.CFrame.LookVector * 1.1 * s })
			end
			task.delay(0.2, function()
				VfxKit.flash(ctx.root, ctx.to, emberGlow:Lerp(WHITE, 0.4), 1.6 * s, 0.3, ctx.reduce)
				for i, shard in shards do
					local out = (shard.Position - ctx.to)
					out = if out.Magnitude > 0.01 then out.Unit else UP
					VfxKit.tween(shard, 0.55, {
						CFrame = (shard.CFrame + out * 3.2 * s + UP * 0.6 * s) * CFrame.Angles(i, i * 0.7, 0),
						Transparency = 1,
						Color = ember,
					}, Enum.EasingStyle.Quart)
				end
				retire(shards, 0.7, false)
				embers(ctx, ctx.to, emberGlow, 26, ember)
				steam(ctx, ctx.to, ctx.glow:Lerp(WHITE, 0.6), 10)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.glow, 0.8, 5 * s, 0.5)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ember, 0.5, 3.6 * s, 0.6)
				LookKit.afterglow(ctx, ctx.to, emberGlow, 10 * s, 3, 1.1)
				VfxKit.shake(0.2, 0.3, ctx.reduce)
			end)
		end,
	},
}

-- Ember + Tempest: Overcharge. Lightning strikes the burning foe and every flame on it leaps up at once: a violet
-- bolt, then a column of fire rings and flame tongues.
looks.ReactionOvercharge = {
	school = "Tempest",
	life = 2,
	beats = {
		Status = function(ctx)
			local s = hit(ctx)
			local ember, emberGlow = colors("Ember")
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 1)
			VfxKit.bolt(ctx.root, ctx.to + UP * 11 * s, ctx.to, ctx.color, {
				width = 0.12 * ctx.scale,
				jag = 1.2 * s,
				forks = 2,
				seconds = 0.35,
				reduce = ctx.reduce,
			})
			VfxKit.flash(ctx.root, ctx.to, ctx.glow, 1.4 * s, 0.25, ctx.reduce)
			task.delay(0.1, function()
				local flames: { BasePart } = {}
				for i = 1, 6 do
					local angle = i * math.pi / 3
					local at = ctx.ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 0.9 * s
					local flame = VfxKit.mesh(
						ctx.root,
						"Flame",
						0.4 * ctx.scale,
						if i % 2 == 0 then ember else emberGlow,
						CFrame.new(at)
					)
					flame.Transparency = 0.1
					VfxKit.tween(flame, 0.35, {
						Size = flame.Size * 2.4,
						CFrame = CFrame.new(at + UP * 1.6 * s),
					}, Enum.EasingStyle.Quart)
					task.delay(0.35, function()
						VfxKit.tween(flame, 0.4, { Transparency = 1, Size = flame.Size * 0.4 })
					end)
					flames[i] = flame
				end
				retire(flames, 0.85, false)
				for k = 0, 2 do
					task.delay(k * 0.08, function()
						LookKit.climb(
							ctx,
							ctx.ground + UP * 0.3,
							if k == 1 then ctx.glow else emberGlow,
							1.4 * s,
							4 * s,
							0.6
						)
					end)
				end
				embers(ctx, ctx.to, emberGlow, 22, ctx.color)
				LookKit.afterglow(ctx, ctx.to, ember, 10 * s, 3, 1)
				VfxKit.shake(0.22, 0.3, ctx.reduce)
			end)
		end,
	},
}

-- Glacier + Tempest: Stormguard. Lightning dances over the Tempest player's frost shield and pours into their hand:
-- the spell they cast hits harder.
looks.ReactionStormguard = {
	school = "Tempest",
	life = 1.6,
	beats = {
		Status = function(ctx)
			local s = ctx.scale
			local frost, frostGlow = colors("Glacier")
			local at = ctx.to
			local shell = VfxKit.part(ctx.root, frostGlow, Vector3.one * 2.4 * s, CFrame.new(at), Enum.PartType.Ball)
			shell.Material = Enum.Material.ForceField
			shell.Color = frost
			shell.Transparency = 0.2
			VfxKit.tween(shell, 0.6, { Size = shell.Size * 1.15, Transparency = 1 })
			retire({ shell }, 0.7, false)
			VfxKit.sound(ctx.root, "SfxStaticCast", at, 1.2)
			local rng = Random.new()
			for k = 0, (if ctx.reduce then 1 else 3) do
				task.delay(k * 0.1, function()
					local a = at + rng:NextUnitVector() * 1.2 * s
					local b = at + rng:NextUnitVector() * 1.2 * s
					VfxKit.bolt(ctx.root, a, b, ctx.color, {
						width = 0.06 * s,
						jag = 0.35 * s,
						forks = 0,
						seconds = 0.25,
						reduce = ctx.reduce,
						rng = rng,
					})
				end)
			end
			local hand = LookKit.hand(ctx)
			LookKit.gather(ctx, hand, ctx.glow, ctx.count(12), 0.45)
			task.delay(0.45, function()
				VfxKit.flash(ctx.root, hand, ctx.glow:Lerp(frostGlow, 0.4), 0.8 * s, 0.25, ctx.reduce)
			end)
		end,
	},
}

-- Glacier + Verdant: Living Bastion. The heal grows into the shield: vines spiral up through it and frost leaves
-- crystallise on its face as it swells.
looks.ReactionLivingBastion = {
	school = "Verdant",
	life = 1.9,
	beats = {
		Status = function(ctx)
			local s = ctx.scale
			local frost, frostGlow = colors("Glacier")
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 0.85)
			local vines: { BasePart } = {}
			for i = 1, 3 do
				local tip =
					VfxKit.part(ctx.root, ctx.color, Vector3.one * 0.22 * s, CFrame.new(ctx.ground), Enum.PartType.Ball)
				VfxKit.trail(tip, ctx.color, 0.18 * s, 0.5, ctx.glow)
				vines[i] = tip
			end
			VfxKit.animate(ctx.root, 0.7, function(alpha)
				for i, tip in vines do
					local angle = alpha * 7 + i * 2.094
					local r = 1.3 * s * (1 - 0.3 * alpha)
					tip.CFrame =
						CFrame.new(ctx.ground + Vector3.new(math.cos(angle) * r, alpha * 2.4 * s, math.sin(angle) * r))
				end
			end)
			retire(vines, 1.3, false)
			task.delay(0.6, function()
				for _, tip in vines do
					VfxKit.tween(tip, 0.3, { Transparency = 1 })
				end
				local dome =
					VfxKit.part(ctx.root, frostGlow, Vector3.one * 2.2 * s, CFrame.new(ctx.to), Enum.PartType.Ball)
				dome.Material = Enum.Material.ForceField
				dome.Color = frost
				dome.Transparency = 0.1
				VfxKit.tween(dome, 0.7, { Size = dome.Size * 1.3, Transparency = 1 })
				retire({ dome }, 0.8, false)
				local leaves = ringOf(ctx, "Petal", 6, ctx.to, 1.3 * s, 0.9 * s, frostGlow)
				for i, leaf in leaves do
					leaf.Material = Enum.Material.Glass
					leaf.Transparency = 0.2
					leaf.Color = if i % 2 == 0 then frostGlow else ctx.glow
					VfxKit.tween(leaf, 0.8, {
						CFrame = leaf.CFrame - leaf.CFrame.LookVector * 0.5 * s + UP * 0.4 * s,
						Transparency = 1,
					})
				end
				retire(leaves, 0.9, false)
				LookKit.burst(ctx, CFrame.new(ctx.to), frostGlow, {
					count = ctx.count(14),
					speed = NumberRange.new(1, 2.5),
					size = 0.16,
					life = 1,
					spread = 180,
					drag = 2,
				})
			end)
		end,
	},
}

-- Ember + Zephyr: Wildfire. Wind catches the flames and whips them into a spinning column of fire round the foe.
looks.ReactionWildfire = {
	school = "Zephyr",
	life = 2.1,
	beats = {
		Status = function(ctx)
			local s = hit(ctx)
			local ember, emberGlow = colors("Ember")
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 0.9)
			local count = if ctx.reduce then 4 else 8
			local flames: { BasePart } = {}
			for i = 1, count do
				local flame = VfxKit.mesh(
					ctx.root,
					"Flame",
					0.55 * ctx.scale,
					if i % 2 == 0 then ember else emberGlow,
					CFrame.new(ctx.ground)
				)
				flame.Transparency = 0.15
				if not ctx.reduce and i % 2 == 1 then
					VfxKit.trail(flame, ctx.glow, 0.2 * s, 0.25, ctx.color)
				end
				flames[i] = flame
			end
			VfxKit.animate(ctx.root, 1.1, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 11
				for i, flame in flames do
					local angle = spin + i * (math.pi * 2 / count)
					local rise = ((i - 1) / count) * 2.4 * s + alpha * 1.2 * s
					local r = 1.5 * s * (1 - 0.35 * alpha)
					flame.CFrame = CFrame.new(ctx.ground + Vector3.new(math.cos(angle) * r, rise, math.sin(angle) * r))
						* CFrame.Angles(0, -angle, math.rad(-20))
					flame.Transparency = 0.15 + 0.85 * math.max(0, alpha - 0.7) / 0.3
				end
			end)
			retire(flames, 1.2, false)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 4.5 * s, 0.5)
			LookKit.burst(ctx, CFrame.new(ctx.ground + UP * 0.5), emberGlow, {
				count = ctx.count(24),
				speed = NumberRange.new(2, 4),
				size = 0.18,
				life = 1.2,
				texture = Textures.Fire,
				spread = 40,
				accel = UP * 3,
				spin = 220,
				fade = ember,
			})
			LookKit.afterglow(ctx, ctx.to, ember, 9 * s, 2.5, 1.2)
		end,
	},
}

-- Zephyr + Tempest: Thunderstorm. The slowing wind round the foe whirls up, and the hit arcs from it to every other
-- foe in turn.
looks.ReactionThunderstorm = {
	school = "Tempest",
	life = 1.8,
	beats = {
		Status = function(ctx)
			local s = hit(ctx)
			local wind, windGlow = colors("Zephyr")
			VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 0.85)
			LookKit.climb(ctx, ctx.ground + UP * 0.3, windGlow, 1.6 * s, 3 * s, 0.5)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), wind, 0.8, 4 * s, 0.45)
			local rng = Random.new()
			local others: { Vector3 } = {}
			for _, id in LookKit.teamOf(ctx) do
				local at = if id ~= ctx.cue.toId then ArenaView.aimPoint(ctx.view, id) else nil
				if at then
					table.insert(others, at)
				end
			end
			for k, at in others do
				task.delay(0.12 + (k - 1) * 0.1, function()
					VfxKit.bolt(ctx.root, ctx.to, at, ctx.color, {
						width = 0.1 * ctx.scale,
						jag = 1 * s,
						forks = 1,
						seconds = 0.35,
						reduce = ctx.reduce,
						rng = rng,
					})
					VfxKit.flash(ctx.root, at, ctx.glow, 1 * s, 0.22, ctx.reduce)
				end)
			end
			VfxKit.flash(ctx.root, ctx.to, ctx.glow:Lerp(windGlow, 0.3), 1.3 * s, 0.25, ctx.reduce)
		end,
	},
}

-- Zephyr + Verdant: Second Wind. A green gust spirals up round the ally, carrying leaves: the healing comes with a
-- fresh breath of wind.
looks.ReactionSecondWind = {
	school = "Verdant",
	life = 1.8,
	beats = {
		Status = function(ctx)
			local s = ctx.scale
			local wind, windGlow = colors("Zephyr")
			VfxKit.sound(ctx.root, "SfxWindBlade", ctx.to, 1.2)
			local pieces: { BasePart } = {}
			for _ = 1, 3 do
				local mote =
					VfxKit.part(ctx.root, windGlow, Vector3.one * 0.2 * s, CFrame.new(ctx.ground), Enum.PartType.Ball)
				VfxKit.trail(mote, windGlow, 0.22 * s, 0.4, wind)
				table.insert(pieces, mote)
				local leaf = VfxKit.mesh(ctx.root, "Petal", 0.6 * s, ctx.glow, CFrame.new(ctx.ground))
				table.insert(pieces, leaf)
			end
			VfxKit.animate(ctx.root, 1, function(alpha)
				local spin = if ctx.reduce then alpha * 2 else alpha * 9
				for i, piece in pieces do
					local k = math.ceil(i / 2)
					local angle = spin + k * 2.094 + (if i % 2 == 0 then 0.5 else 0)
					local r = 1.2 * s * (1 + 0.2 * math.sin(alpha * 6))
					piece.CFrame = CFrame.new(
						ctx.ground + Vector3.new(math.cos(angle) * r, alpha * 3 * s, math.sin(angle) * r)
					) * CFrame.Angles(0, -angle, 0)
					piece.Transparency = math.max(0, alpha - 0.65) / 0.35
				end
			end)
			retire(pieces, 1.1, false)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), wind, 0.6, 3.5 * s, 0.5)
			LookKit.burst(ctx, CFrame.new(ctx.to), ctx.glow, {
				count = ctx.count(12),
				speed = NumberRange.new(0.8, 2),
				size = 0.18,
				life = 1.2,
				spread = 180,
				accel = UP * 1.5,
				drag = 1.5,
			})
		end,
	},
}

-- A boss enters a phase: it surges in the phase's school. Verdant: thorned roots burst up round it and a green
-- shockwave runs out. Anything else: a pillar of power, shock rings and crackling arcs.
local function phaseSchool(ctx: Context): string
	local snapshot = ctx.view and ctx.view.snapshot
	local kind: string? = nil
	if snapshot then
		for _, p in snapshot.participants do
			if p.id == ctx.cue.toId then
				kind = p.enemyKind
			end
		end
	end
	return TelegraphArt.phaseSchool(kind, ctx.cue.phase or 1)
end

looks.BossSurge = {
	school = "Tempest",
	life = 2.6,
	beats = {
		Status = function(ctx)
			local school = phaseSchool(ctx)
			local main, glow = colors(school)
			local s = ctx.stage * 1.3
			VfxKit.shake(0.45, 0.6, ctx.reduce)
			VfxKit.flash(ctx.root, ctx.to, glow:Lerp(WHITE, 0.3), 2.4 * s, 0.35, ctx.reduce)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), main, 1.5, 9 * s, 0.7)
			task.delay(0.15, function()
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), glow, 1, 7 * s, 0.6)
			end)
			LookKit.afterglow(ctx, ctx.to, glow, 16 * s, 4, 1.6)
			if school == "Verdant" then
				VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 0.6)
				local thorns: { BasePart } = {}
				for i = 1, 8 do
					local angle = i * math.pi / 4 + 0.2
					local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
					local base = ctx.ground + out * 2.2 * s - UP * 1.5 * s
					local thorn = VfxKit.mesh(
						ctx.root,
						"Shard",
						1.6 * s,
						if i % 2 == 0 then main else main:Lerp(Color3.new(), 0.45),
						CFrame.lookAt(base, base - (UP * 2 + out))
					)
					thorn.Material = Enum.Material.SmoothPlastic
					VfxKit.tween(thorn, 0.3, { CFrame = thorn.CFrame + UP * 1.9 * s }, Enum.EasingStyle.Back)
					task.delay(1.3, function()
						VfxKit.tween(thorn, 0.6, { CFrame = thorn.CFrame - UP * 2 * s, Transparency = 1 })
					end)
					thorns[i] = thorn
				end
				retire(thorns, 2, false)
				LookKit.burst(ctx, CFrame.new(ctx.ground + UP * 0.6), glow, {
					count = ctx.count(30),
					speed = NumberRange.new(3, 6),
					size = 0.3,
					life = 1.4,
					texture = Textures.Spark,
					spread = 60,
					accel = -UP * 3,
					drag = 1.5,
				})
			else
				VfxKit.sound(ctx.root, "SfxStaticCrack", ctx.to, 0.7)
				local pillar = VfxKit.part(
					ctx.root,
					glow,
					Vector3.new(1.2 * s, 0.2, 1.2 * s),
					CFrame.new(ctx.ground),
					Enum.PartType.Cylinder
				)
				pillar.CFrame = CFrame.new(ctx.ground) * CFrame.Angles(0, 0, math.rad(90))
				pillar.Transparency = 0.25
				VfxKit.tween(pillar, 0.35, {
					Size = Vector3.new(18 * s, 1.6 * s, 1.6 * s),
					CFrame = CFrame.new(ctx.ground + UP * 9 * s) * CFrame.Angles(0, 0, math.rad(90)),
				}, Enum.EasingStyle.Quart)
				task.delay(0.4, function()
					VfxKit.tween(pillar, 0.8, { Transparency = 1, Size = Vector3.new(18 * s, 0.3, 0.3) })
				end)
				retire({ pillar }, 1.3, false)
				local rng = Random.new()
				for k = 0, (if ctx.reduce then 1 else 4) do
					task.delay(0.1 + k * 0.12, function()
						local a = ctx.to + rng:NextUnitVector() * 2.5 * s
						VfxKit.bolt(ctx.root, ctx.to + UP * 1.5 * s, a, main, {
							width = 0.1 * s,
							jag = 0.7 * s,
							forks = 1,
							seconds = 0.3,
							reduce = ctx.reduce,
							rng = rng,
						})
					end)
				end
			end
		end,
	},
}

return looks
