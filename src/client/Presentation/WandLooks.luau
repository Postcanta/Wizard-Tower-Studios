--!strict
-- P17: the wand's look (BattleRules.Wand). Owner: A. Deliberately small and quick next to any spell: a short flick of
-- light at the wand tip, a violet-white spark with a thin trail on a shallow arc, and a small star-shaped pop on the
-- target. No camera shake, no ground marks; reduce motion drops the trail's sparkle and the pop's motes.
local LookKit = require("./LookKit")
local VfxKit = require("./VfxKit")

type Context = LookKit.Context
type Look = LookKit.Look

local WHITE = Color3.new(1, 1, 1)
local looks: { [string]: Look } = {}

looks.WandSpark = {
	school = "Arcane",
	life = 1.2,
	beats = {
		Rune = function(ctx: Context)
			local at = LookKit.hand(ctx)
			VfxKit.flash(ctx.root, at, ctx.glow, 0.6 * ctx.stage, 0.2, ctx.reduce)
		end,
		Projectile = function(ctx: Context)
			local size = 0.35 * ctx.stage
			local core = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(WHITE, 0.4),
				Vector3.one * size,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			VfxKit.trail(core, ctx.glow, 0.5 * size, 0.18, ctx.color)
			if not ctx.reduce then
				LookKit.stream(ctx, core, ctx.color, 25, {
					count = 0,
					speed = NumberRange.new(0.2, 0.6),
					size = 0.25,
					life = 0.25,
				})
			end
			LookKit.fly(ctx, 0.6 * ctx.stage, function(frame, alpha)
				core.CFrame = frame
				if alpha >= 1 then
					core.Transparency = 1
				end
			end)
		end,
		Impact = function(ctx: Context)
			local s = LookKit.hit(ctx) * 0.6
			VfxKit.sound(ctx.root, "SfxImpact", ctx.to, 1.6)
			VfxKit.flash(ctx.root, ctx.to, ctx.glow, 0.9 * s, 0.2, ctx.reduce)
			VfxKit.ring(ctx.root, LookKit.facing(ctx, ctx.to), ctx.glow:Lerp(WHITE, 0.5), 0.2 * s, 1.4 * s, 0.2)
			if not ctx.reduce then
				LookKit.burst(ctx, CFrame.new(ctx.to), ctx.color, {
					count = ctx.count(8),
					speed = NumberRange.new(1, 2.5),
					size = 0.2,
					life = 0.4,
				})
			end
		end,
	},
}

return looks
