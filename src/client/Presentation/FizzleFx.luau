--!strict
-- P13: the moment a spell fizzles (Fizzle): the burst from the wand in the school's matter, a puff of smoke, the
-- floating FIZZLE! over the caster, the camera's small jolt and the sound. Owner: A. Local presentation only; GlyphCasting
-- calls `pop` when a fizzling glyph collapses, and `broken` plays a broken charge's fizzle on its enemy (no glyph).
-- Everything is built in the cast's holder or the battle's effects folder, so it goes when they do.

local TweenService = game:GetService("TweenService")

local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local Fizzle = require("@game/ReplicatedStorage/Shared/Art/Fizzle")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local VfxKit = require("./VfxKit")

type Cue = EffectPlan.Cue

local FizzleFx = {}

local T = VfxKit.Textures

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

-- The universal sound and the school's layer, started so their sputter lands on the pop. Silent until their ids are in
-- AssetRegistry.
function FizzleFx.sound(parent: Instance, school: string, at: Vector3)
	VfxKit.sound(parent, Fizzle.Sound, at)
	VfxKit.sound(parent, Fizzle.look(school).sound, at)
end

-- FIZZLE! over the caster: it pops in, floats up a little and fades. With reduce motion it just shows and fades.
function FizzleFx.text(parent: Instance, at: Vector3, school: string, reduce: boolean)
	local anchor = VfxKit.part(parent, Color3.new(), Vector3.one * 0.2, CFrame.new(at), nil, true)
	anchor.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Name = "Fizzle"
	gui.Adornee = anchor
	gui.Size = UDim2.fromScale(4.4, 1.3) -- studs: reads the same on a phone and a monitor at the battle's distances
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = Fizzle.Text
	label.TextColor3 = hex(Fizzle.look(school).sparks):Lerp(Color3.new(1, 1, 1), 0.35)
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Color = Palette.color(school):Lerp(Color3.new(0, 0, 0), 0.55)
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = if reduce then 1 else 0.4
	scale.Parent = label
	gui.Parent = anchor
	local seconds = Fizzle.TextSeconds
	if not reduce then
		TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
		VfxKit.tween(anchor, seconds, { CFrame = CFrame.new(at + Vector3.new(0, 1.1, 0)) }, Enum.EasingStyle.Quad)
	end
	local fade = TweenInfo.new(seconds * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, seconds * 0.6)
	TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	task.delay(seconds + 0.1, function()
		anchor:Destroy()
	end)
end

-- Pieces flung out from `at` that fall, tumble and turn (ice fragments, wilting leaves), then fade.
local function pieces(parent: Instance, at: Vector3, look: Fizzle.SchoolLook, count: number, rng: Random)
	local name = look.pieces :: string
	local from = hex(look.pieceColor or look.sparks)
	local to = hex(look.pieceFade or look.sparks)
	for _ = 1, count do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.2, 1), rng:NextNumber(-1, 1)).Unit
		local spin = CFrame.Angles(rng:NextNumber(0, 6.3), rng:NextNumber(0, 6.3), rng:NextNumber(0, 6.3))
		local part = VfxKit.mesh(parent, name, rng:NextNumber(0.35, 0.6), from, CFrame.new(at) * spin)
		if name == "Petal" then
			part.Material = Enum.Material.SmoothPlastic -- a leaf, not a light
		end
		local speed = rng:NextNumber(2.5, 5)
		local life = rng:NextNumber(0.6, 0.95)
		local turn = CFrame.Angles(rng:NextNumber(-4, 4), rng:NextNumber(-4, 4), 0)
		local start = part.CFrame
		VfxKit.animate(part, life, function(k)
			local t = k * life
			local p = at + dir * speed * t - Vector3.new(0, 0.5 * look.fall * t * t, 0)
			part.CFrame = CFrame.new(p) * start.Rotation * turn:Lerp(CFrame.identity, 1 - k)
			part.Color = from:Lerp(to, k)
			part.Transparency = math.clamp((k - 0.55) / 0.45, 0, 1)
			if k >= 1 then
				part:Destroy()
			end
		end)
	end
end

export type PopOptions = {
	reduce: boolean,
	scale: number?, -- 1: a player's wand; bigger for an enemy or a broken charge
	glyph: Vector3?, -- where the glyph collapsed to (the arcs and ring play there); nil: at the wand
	facing: CFrame?, -- the caster's facing: the gust blows off to its side
	textAt: Vector3?, -- where FIZZLE! shows; nil: no text
}

-- The fizzle's pop at the wand: a small flash, the school's burst, a puff of smoke, then the text and the jolt.
function FizzleFx.pop(parent: Instance, school: string, at: Vector3, o: PopOptions)
	local look = Fizzle.look(school)
	local scale = o.scale or 1
	local small = VfxKit.small()
	local rng = Random.new()
	local sparks, smoke = hex(look.sparks), hex(look.smoke)
	local center = o.glyph or at
	local function n(count: number): number
		return math.max(1, math.ceil(count * scale * (if small then 0.5 else 1) * (if o.reduce then 0.5 else 1)))
	end
	VfxKit.flash(parent, at, sparks, 0.7 * scale, 0.22, o.reduce)
	-- Smoke: a soft puff that drifts up and spreads (dark for Ember, frosty for Glacier...).
	VfxKit.burst(parent, CFrame.new(at), smoke, {
		count = n(7),
		speed = NumberRange.new(0.6, 1.8),
		size = 1.1 * scale,
		life = 1.1,
		texture = T.Smoke,
		accel = Vector3.new(0, 1.2, 0),
		drag = 2,
		spin = 60,
		glow = 0,
		fade = smoke:Lerp(Color3.new(0.5, 0.5, 0.5), 0.3),
	})
	if o.reduce then
		if o.textAt then
			FizzleFx.text(parent, o.textAt, school, true)
		end
		return
	end
	-- Sparks spat from the wand, then falling (embers drop, Tempest's sparks hang, Zephyr's blow off).
	local facing = o.facing or CFrame.new(at)
	local up = if look.gust
		then CFrame.lookAt(at, at + facing.RightVector) * CFrame.Angles(-math.pi / 2, 0, 0)
		else CFrame.new(at)
	VfxKit.burst(parent, up, sparks, {
		count = n(16),
		speed = if look.gust then NumberRange.new(7, 12) else NumberRange.new(2.5, 6),
		size = 0.22 * scale,
		life = 0.7,
		texture = if school == "Ember" then T.Fire else T.Spark,
		spread = if look.gust then 25 else 180,
		accel = Vector3.new(0, -look.fall, 0),
		drag = if look.gust then 3 else 1,
		fade = smoke,
	})
	if look.pieces then
		pieces(parent, center, look, n(if look.pieces == "Shard" then 7 else 6), rng)
	end
	for _ = 1, look.bolts do
		local to = center
			+ Vector3.new(rng:NextNumber(-1.4, 1.4), rng:NextNumber(-1, 1.2), rng:NextNumber(-1.4, 1.4)) * scale
		VfxKit.bolt(parent, center, to, sparks, {
			width = 0.05 * scale,
			jag = 0.6,
			forks = 1,
			seconds = 0.16 + rng:NextNumber(0, 0.12),
			reduce = false,
			rng = rng,
		})
	end
	if look.ring then
		local axis = CFrame.lookAt(center, center + facing.LookVector) * CFrame.Angles(math.pi / 2, 0, 0)
		VfxKit.ring(parent, axis, sparks, 0.4 * scale, 2.6 * scale, 0.35)
	end
	if o.textAt then
		FizzleFx.text(parent, o.textAt, school, false)
	end
	VfxKit.shake(Fizzle.Shake, 0.2, false)
end

-- A broken charge (P9): the gathered power shivers for a moment, then pops in the school's matter with FIZZLE!.
function FizzleFx.broken(view: ArenaView.ArenaView, cue: Cue, folder: Folder, reduce: boolean): Instance?
	local at = ArenaView.aimPoint(view, cue.toId)
	if not at then
		return nil
	end
	local holder = VfxKit.group(folder, cue.duration + 1.5)
	local school = cue.color
	local frame = ArenaView.castFrame(view, cue.toId) or CFrame.new(at)
	local lead = if reduce then 0 else Fizzle.SoundLead
	FizzleFx.sound(holder, school, at)
	task.delay(lead, function()
		if holder.Parent then
			FizzleFx.pop(holder, school, at, {
				reduce = reduce,
				scale = cue.scale,
				facing = frame,
				textAt = at + Vector3.new(0, Fizzle.TextHeight + 1.5, 0),
			})
		end
	end)
	return holder
end

return FizzleFx
