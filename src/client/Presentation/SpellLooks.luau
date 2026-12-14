--!strict
-- Signature spell looks (A: VFX overhaul). Owner: A.
-- A look gives a spell its school's identity at each beat EffectPlan times: Rune (the casting flourish while the rune
-- is drawn), Projectile (the flight), Strike (the charge before a strike lands), Impact (the hit), Heal (the
-- manifestation), Shield (a ward forming, A batch 2) and Status (a cleanse, where the look has one). Beats start when EffectPlan says and hits land on the Impact beat, so health and the log change at
-- the moment of impact (U23); a look only decorates what the server decided. `power` (the spell's energy cost)
-- scales the spectacle. Reduce motion keeps every beat readable but drops shakes, flicker, orbits and most particles.
-- Sizes below are authored at arm's length; STAGE grows every size, reach and particle for the battle camera, which
-- sits about 50 studs from the enemy row (seen in Studio: at 1x an impact was a dot).

local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local EmberLooks = require("./EmberLooks")
local GlacierLooks = require("./GlacierLooks")
local LookKit = require("./LookKit")
local ReactionLooks = require("./ReactionLooks")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local TempestLooks = require("./TempestLooks")
local VerdantLooks = require("./VerdantLooks")
local WandLooks = require("./WandLooks")
local ZephyrLooks = require("./ZephyrLooks")
local VfxKit = require("./VfxKit")

type Cue = EffectPlan.Cue
export type Context = LookKit.Context
type Look = LookKit.Look

local SpellLooks = {}

local UP = LookKit.UP
local STAGE = LookKit.STAGE

-- Each school's looks live in their own module (batch 1: Ember, batch 2: Glacier, batch 3: Tempest, batch 4: Verdant,
-- batch 5: Zephyr). Batch 7: the team-up reactions and boss phase surges.
local looks: { [string]: Look } = table.clone(EmberLooks)
for _, school in { GlacierLooks, TempestLooks, VerdantLooks, ZephyrLooks, ReactionLooks, WandLooks } do
	for name, look in school do
		looks[name] = look
	end
end

SpellLooks.Looks = looks

-- Plays a cue's signature beat. Returns the beat's holder and how long it lives, or nil when the look has no beat
-- for this cue (the plain effect plays instead).
function SpellLooks.play(view: ArenaView.ArenaView, folder: Instance, cue: Cue, reduce: boolean): (Model?, number)
	local look = cue.look and looks[cue.look]
	local beat = look and look.beats[cue.effect]
	local to = ArenaView.aimPoint(view, cue.toId)
	if not (look and beat and to) then
		return nil, 0
	end
	local from = if cue.fromId then ArenaView.aimPoint(view, cue.fromId) else nil
	local groundId = if cue.effect == "Rune" and cue.fromId then cue.fromId else cue.toId
	local ground = ArenaView.groundPoint(view, groundId)
	local small = VfxKit.small()
	local power = 0.8 + 0.2 * (cue.power or 1)
	local root = Instance.new("Model")
	root.Name = `{cue.look}{cue.effect}`
	root.Parent = folder
	local context: Context = {
		view = view,
		root = root,
		cue = cue,
		from = from or to,
		to = to,
		ground = ground or (to - UP * 3),
		color = Palette.color(look.school),
		glow = Palette.color(look.school .. "Glow"),
		power = power,
		scale = power * STAGE,
		stage = STAGE,
		reduce = reduce,
		count = function(n: number): number
			return math.max(1, math.floor(n * (if reduce then 0.4 else 1) * (if small then 0.6 else 1)))
		end,
	}
	local ok, problem = pcall(beat, context)
	if not ok then
		warn(`SpellLooks {root.Name}: {problem}`)
	end
	return root, look.life
end

return SpellLooks
