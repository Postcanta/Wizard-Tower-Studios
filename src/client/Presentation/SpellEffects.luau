--!strict
-- Plays a round's spell effects and sounds in the arena (A10). Owner: A.
-- EffectPlan decides what happens when; this clones the Studio VFX templates (ReplicatedStorage.Assets.Vfx),
-- tints them with the palette and moves them between the daises. Missing templates fall back to a plain glowing
-- ball, and sounds are skipped until they have real asset ids, so nothing here can break a battle.

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local ArenaView = require("./ArenaView")
local AssetRegistry = require("@game/ReplicatedStorage/Shared/Art/AssetRegistry")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local FizzleFx = require("./FizzleFx")
local GlyphCasting = require("./GlyphCasting")
local SpellLooks = require("./SpellLooks")
local StatusFx = require("./StatusFx")
local StatusVisuals = require("./StatusVisuals")

type Cue = EffectPlan.Cue

local SpellEffects = {}

SpellEffects.MaxLive = 12 -- performance budget: effects alive at once; extra cues are skipped
SpellEffects.StrikeHeight = 30

local live = 0

local function track(instance: Instance, seconds: number)
	live += 1
	Debris:AddItem(instance, seconds)
	instance.Destroying:Once(function()
		live -= 1
	end)
end

local function tint(root: Instance, color: Color3)
	local sequence = ColorSequence.new(color)
	for _, d in root:GetDescendants() do
		if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then
			d.Color = sequence
		elseif d:IsA("PointLight") then
			d.Color = color
		end
	end
	if root:IsA("BasePart") and root.Transparency < 1 then
		root.Color = color
	end
end

local function emit(root: Instance, count: number)
	for _, d in root:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			d:Emit(count)
		end
	end
end

local function makePart(cue: Cue): BasePart
	local key = cue.template
	local template = key and ArenaView.findAsset(key)
	local part: BasePart
	if template and template:IsA("BasePart") then
		part = template:Clone()
	else
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(1, 1, 1)
		ball.Material = Enum.Material.Neon
		part = ball
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size *= cue.scale
	tint(part, Palette.color(cue.color))
	return part
end

local function playSound(cue: Cue, at: Vector3, folder: Folder)
	local id = cue.sound and AssetRegistry.contentId(cue.sound)
	if not id then
		return -- no uploaded sound yet
	end
	local holder = Instance.new("Part")
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.Transparency = true, false, false, 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Position = at
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.PlaybackSpeed = 0.9 + math.random() * 0.2
	sound.Volume = AssetRegistry.volume(cue.sound :: string)
	sound.Parent = holder
	holder.Parent = folder
	sound:Play()
	Debris:AddItem(holder, 4)
end

local function fadeEnemy(model: Model, seconds: number)
	local info = TweenInfo.new(seconds)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			TweenService:Create(d, info, { Transparency = 0.85 }):Play()
		elseif d:IsA("PointLight") then
			TweenService:Create(d, info, { Brightness = 0 }):Play()
		end
	end
end

local function playCue(view: ArenaView.ArenaView, cue: Cue, reduce: boolean)
	local folder = ArenaView.effectsFolder(view)
	local target = ArenaView.aimPoint(view, cue.toId)
	if not (folder and target) or live >= SpellEffects.MaxLive then
		return
	end
	local origin = if cue.fromId then ArenaView.aimPoint(view, cue.fromId) else nil
	playSound(cue, origin or target, folder)

	-- A batch 6: a cue about a lasting status plays on its aura too. Landing again flares it (a new one forms in by
	-- itself as the screen catches up); a status that acts (a burn burns, a frozen turn is lost) flares it instead of
	-- a separate one-off look; one shrugged off forms greyed and falls apart.
	local onAura = false
	if cue.aura then
		local kind = if cue.effect == "Burn" then "Burn" else cue.status or ""
		if cue.resisted then
			onAura = StatusFx.resist(view, cue.toId, kind)
		elseif cue.pulse then
			onAura = StatusFx.pulse(view, cue.toId, kind)
		else
			StatusFx.land(view, cue.toId, kind)
		end
	end

	-- A (VFX overhaul): signature looks play their own beat; a Rune beat still draws the rune.
	if cue.look then
		local holder, life = SpellLooks.play(view, folder, cue, reduce)
		if holder then
			track(holder, life)
			if cue.effect ~= "Rune" then
				return
			end
		end
	end

	if cue.effect == "Fizzle" then
		-- P13: a broken charge fizzles out on its enemy (FizzleFx), no glyph.
		local holder = FizzleFx.broken(view, cue, folder, reduce)
		if holder then
			track(holder, cue.duration + 1.5)
		end
		return
	end

	if cue.effect == "Rune" then
		local holder = GlyphCasting.draw(view, cue, folder)
		if holder then
			track(holder, cue.duration + 0.1)
		end
		return
	end

	if cue.effect == "Defeated" then
		local model = ArenaView.enemyModel(view, cue.toId)
		if model then
			fadeEnemy(model, cue.duration)
		end
		return
	end

	if cue.effect == "Heal" or cue.effect == "Status" then
		if onAura then
			return
		end
		-- A31: built in code (StatusVisuals), placed on the target's dais.
		local ground, height = ArenaView.groundPoint(view, cue.toId)
		local kind = if cue.effect == "Heal" then "Heal" else cue.status or ""
		local model = ground
			and StatusVisuals.burst(kind, ground, height, cue.duration, { resisted = cue.resisted, pulse = cue.pulse })
		if model then
			model.Parent = folder
			track(model, cue.duration + 1)
		end
		return
	end

	local part = makePart(cue)
	if cue.effect == "Projectile" then
		local from = origin or target
		part.CFrame = CFrame.lookAt(from, target)
		part.Parent = folder
		track(part, cue.duration + 0.1)
		local tween = TweenInfo.new(math.max(cue.duration, 0.05), Enum.EasingStyle.Linear)
		TweenService:Create(part, tween, { CFrame = CFrame.lookAt(target, target + (target - from).Unit) }):Play()
	elseif cue.effect == "Strike" then
		local height = SpellEffects.StrikeHeight
		part.Size = Vector3.new(part.Size.X, height, part.Size.Z)
		part.CFrame = CFrame.new(target + Vector3.new(0, height / 2, 0))
		part.Parent = folder
		track(part, cue.duration + 0.1)
		TweenService:Create(part, TweenInfo.new(cue.duration), { Transparency = 1 }):Play()
	elseif cue.effect == "Shield" then
		local size = part.Size
		part.Size = size * 0.4
		part.CFrame = CFrame.new(target)
		part.Parent = folder
		track(part, cue.duration + 0.1)
		TweenService:Create(part, TweenInfo.new(cue.duration, Enum.EasingStyle.Back), { Size = size }):Play()
	else -- Impact, Burn, Pass: a burst where the target stands
		part.CFrame = CFrame.new(target)
		part.Parent = folder
		track(part, cue.duration + 1.5)
		local count = if cue.effect == "Pass" then 6 else math.floor(18 * cue.scale)
		emit(part, count)
		local light = part:FindFirstChildWhichIsA("PointLight", true)
		if light then
			TweenService:Create(light, TweenInfo.new(cue.duration), { Brightness = 0 }):Play()
		end
		if part.Transparency < 1 then
			TweenService:Create(part, TweenInfo.new(cue.duration), { Transparency = 1 }):Play()
		end
	end
end

-- The player's "reduce motion" setting (U22): runes show whole instead of being drawn (A29). BattleState uses the
-- same setting to time the screen to the effects (U23).
function SpellEffects.reduceMotion(): boolean
	local ok, reduced = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and reduced == true
end

-- Plays one presentation batch. Safe to call with batches from another battle (they are ignored).
function SpellEffects.play(view: ArenaView.ArenaView, batch: CombatTypes.PresentationBatch, reduceMotion: boolean?)
	if batch.battleId ~= view.battleId then
		return
	end
	local reduce = if reduceMotion == nil then SpellEffects.reduceMotion() else reduceMotion
	local cues = EffectPlan.plan(batch.events, { reduceMotion = reduce })
	StatusFx.note(view, batch.events)
	for _, cue in cues do
		task.delay(cue.at, playCue, view, cue, reduce)
	end
end

return SpellEffects
