--!strict
-- Verdant's signature looks (A: VFX overhaul; batch 4). Owner: A.
-- Verdant is life that grows: vines that reach out and coil, leaves that unfurl, buds that swell and open, roots of
-- light that run through the dais, grass that springs up round a healed ally, and pollen that drifts up and hangs in
-- the warm air. Its emerald glows like sun through leaves and its light is steady. Its blows lash and crush (thorns,
-- splinters, a treant's fist); its gifts grow up out of the ground. The regrowth, the bond and the rebirth play in
-- these looks (EffectPlan's ownStatus); a status a Verdant spell doesn't own keeps its own look (StatusVisuals). The
-- launch sound is the plan's (it plays as the flight, strike or shield starts); a look adds the sounds of what lands.

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaView = require("./ArenaView")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local LookKit = require("./LookKit")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local VfxKit = require("./VfxKit")

type Context = LookKit.Context
type Look = LookKit.Look

local WHITE, UP = LookKit.WHITE, LookKit.UP
local T = VfxKit.Textures
local burst, stream, hand, fly, scatter = LookKit.burst, LookKit.stream, LookKit.hand, LookKit.fly, LookKit.scatter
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
local PETAL = VfxKit.MeshSizes.Petal
local SHARD = VfxKit.MeshSizes.Shard

local VINE = Color3.fromRGB(36, 128, 70) -- a living vine: glowing, a shade deeper than the school's emerald
local LEAF = Color3.fromRGB(40, 96, 58) -- a leaf in shade (lit by the arena, not glowing)
local BARK = Palette.color("Bark")
local HEARTWOOD = Color3.fromRGB(156, 116, 78) -- splinters: wood split open
local MOSS = Color3.fromRGB(66, 108, 54)
local GRASS = Palette.color("LeafLight")
local THORN = Color3.fromRGB(236, 226, 196)
local POLLEN = Color3.fromRGB(255, 226, 120)
local BLOSSOM = Color3.fromRGB(240, 120, 170) -- deep enough to stay pink when it glows (paler glows white)
local DEW = Color3.fromRGB(120, 218, 210) -- tinted enough to read as water when it glows
local BLIGHT = Color3.fromRGB(128, 92, 140) -- what a cleanse lifts off: soot from burns, the murk of a hex
local DUST = Color3.fromRGB(150, 128, 100)

local SEGMENTS = 12 -- joints in a vine
local CANOPY_HEIGHT = 8.5 -- Sanctuary's canopy hangs this far above the allies' aim points
local GUARDIAN_HEIGHT = 10 -- times the stage: the Ancient Guardian towers over the enemy row
local GUARDIAN_BACK = 3.2 -- times the stage: how far behind the target's dais it rises

local looks: { [string]: Look } = {}

-- Emerald toward the ivory glow: young leaves, buds and light through them.
local function lit(ctx: Context, k: number): Color3
	return ctx.color:Lerp(ctx.glow, k)
end

-- How tall the target stands above its dais (its aim height): growth fits the body, not the spell's power.
local function stature(ctx: Context): number
	return math.max(ctx.to.Y - ctx.ground.Y, 2)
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

local function stick(ctx: Context, color: Color3, width: number, a: Vector3, b: Vector3): BasePart
	local piece = VfxKit.part(ctx.root, color, Vector3.new(0.05, width, width), CFrame.new(a), Enum.PartType.Cylinder)
	span(piece, a, b, width)
	return piece
end

-- A leaf (the petal mesh) `length` studs long at `cframe`, its tip forward; a shaded one is lit, not glowing.
local function leaf(ctx: Context, length: number, color: Color3, cframe: CFrame, shaded: boolean?): BasePart
	local piece = VfxKit.mesh(ctx.root, "Petal", length / PETAL.Z, color, cframe)
	if shaded then
		piece.Material = Enum.Material.SmoothPlastic
	end
	return piece
end

-- Petals round `center`'s up axis (a flower, a bud, a lotus), each remembering its turn for hingePetals.
local function petals(
	ctx: Context,
	center: CFrame,
	count: number,
	scale: number,
	color: Color3,
	offset: number
): { BasePart }
	local list = {}
	for i = 1, count do
		local yaw = i * math.pi * 2 / count + offset
		local petal = VfxKit.mesh(ctx.root, "Petal", scale, color, center * CFrame.Angles(0, yaw, 0))
		petal:SetAttribute("Yaw", yaw)
		table.insert(list, petal)
	end
	return list
end

-- Hinges each petal at `center` and tips it up by `pitch` (90 degrees is a closed bud; 0 lies open and flat).
local function hingePetals(list: { BasePart }, center: CFrame, scale: number, pitch: number)
	local half = PETAL.Z * scale / 2
	for _, petal in list do
		local yaw = petal:GetAttribute("Yaw") :: number
		petal.CFrame = center * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, -half)
	end
end

-- A small flower at `center` (it opens toward `center`'s up) that opens after `wait` over `opening`; it holds until
-- `seconds` and then fades. Returns its pieces.
local function flower(
	ctx: Context,
	center: CFrame,
	count: number,
	scale: number,
	color: Color3,
	wait: number,
	seconds: number
): { BasePart }
	local list = petals(ctx, center, count, scale, color, math.random() * math.pi)
	hingePetals(list, center, scale, math.rad(88))
	local heart = VfxKit.part(ctx.root, POLLEN, Vector3.one * 0.35 * scale, center, Enum.PartType.Ball)
	for _, petal in list do
		petal.Transparency = 1
	end
	heart.Transparency = 1
	local opening = if ctx.reduce then 0.12 else 0.3
	task.delay(wait, function()
		for _, petal in list do
			petal.Transparency = 0.05
		end
		heart.Transparency = 0
		VfxKit.animate(ctx.root, opening, function(alpha)
			hingePetals(list, center, scale, math.rad(88 - 62 * (1 - (1 - alpha) ^ 3)))
		end)
	end)
	task.delay(math.max(seconds - 0.35, wait + opening), function()
		for _, petal in list do
			VfxKit.tween(petal, 0.35, { Transparency = 1 })
		end
		VfxKit.tween(heart, 0.35, { Transparency = 1 })
	end)
	local pieces = table.clone(list)
	table.insert(pieces, heart)
	retire(pieces, seconds + 0.05, false)
	return pieces
end

-- Grass and shoots that spring up in a ring round `at` (a dais top), leaning out; they hold, then sink back.
local function blades(ctx: Context, at: Vector3, count: number, radius: number, height: number, hold: number)
	local r = math.min(radius, DAIS_TOP - 0.15)
	local turn = math.random() * math.pi * 2
	local pieces: { BasePart } = {}
	for i = 1, count do
		local angle = turn + i * math.pi * 2 / count + (math.random() - 0.5) * 0.4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local base = at + out * r * (0.85 + 0.15 * math.random()) + UP * 0.05
		local rise = (UP * 3 + out * (0.7 + math.random() * 0.7)).Unit
		local h = height * (0.7 + 0.5 * math.random())
		local full = Vector3.new(0.24, 0.08, 1) * h
		-- Lit by the arena, with a glowing blade here and there (all glowing, it read as ice).
		local blade = VfxKit.mesh(ctx.root, "Petal", 1, if i % 3 == 0 then ctx.color else GRASS, CFrame.new(base))
		if i % 3 ~= 0 then
			blade.Material = Enum.Material.SmoothPlastic
		end
		blade.Size = full * 0.05
		blade.CFrame = CFrame.lookAt(base, base + rise, out)
		local middle = base + rise * h / 2
		VfxKit.tween(blade, 0.22, {
			Size = full,
			CFrame = CFrame.lookAt(middle, middle + rise, out),
		}, Enum.EasingStyle.Back)
		task.delay(0.22 + hold, function()
			VfxKit.tween(blade, 0.35, {
				Size = full * 0.1,
				CFrame = CFrame.lookAt(base, base + rise, out),
				Transparency = 1,
			})
		end)
		pieces[i] = blade
	end
	retire(pieces, 0.6 + hold, false)
end

-- Pollen: warm motes that drift up and hang.
local function pollen(ctx: Context, at: Vector3, count: number, spread: number?)
	burst(ctx, CFrame.new(at), POLLEN, {
		count = ctx.count(count),
		speed = NumberRange.new(1, 3),
		size = 0.22,
		life = 1.8,
		drag = 1.5,
		accel = UP * 1.2,
		spread = spread or 70,
		fade = ctx.glow,
	})
end

-- Pieces that burst out of `at` and tumble away: thorns, torn leaves, splinters.
local function debris(
	ctx: Context,
	at: Vector3,
	count: number,
	mesh: string,
	length: number,
	colors: { Color3 },
	reach: number,
	material: Enum.Material?
)
	local size = (VfxKit.MeshSizes :: any)[mesh] :: Vector3
	local pieces: { BasePart } = {}
	for i = 1, count do
		local piece = VfxKit.mesh(
			ctx.root,
			mesh,
			length * (0.7 + 0.5 * math.random()) / size.Z,
			colors[(i - 1) % #colors + 1],
			CFrame.new(at)
		)
		if material then
			piece.Material = material
		end
		pieces[i] = piece
	end
	scatter(at, pieces, reach, 0.75)
	retire(pieces, 0.8, false)
end

-- Shoots that spear up out of the dais round `at`, leaning out (thorns, or roots of wood); they hold, then sink.
local function thicket(
	ctx: Context,
	at: Vector3,
	count: number,
	length: number,
	reach: number,
	hold: number,
	wood: boolean?
)
	local r = math.min(reach, DAIS_TOP - 0.2)
	local turn = math.random() * math.pi
	local mesh = if wood then "Lance" else "Shard"
	local k = length / (if wood then VfxKit.MeshSizes.Lance.Z else SHARD.Z)
	local pieces: { BasePart } = {}
	for i = 1, count do
		local angle = turn + i * math.pi * 2 / count
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local base = at + out * r
		local lean = (UP * 2 + out * 1.1).Unit
		local sunk = base - UP * length * 0.6
		local color = if wood then BARK else if i % 2 == 0 then VINE else THORN
		local spike =
			VfxKit.mesh(ctx.root, mesh, k * (0.8 + 0.4 * math.random()), color, CFrame.lookAt(sunk, sunk + lean))
		if wood then
			spike.Material = Enum.Material.Wood
		end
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

-- Glowing lines that race out over the ground from `at` (roots of light, or the cracks a blow splits in the stone),
-- each with a kink; they fade over the second half of `seconds`. `reach` is not held to the dais.
local function cracks(ctx: Context, at: Vector3, count: number, reach: number, seconds: number, color: Color3)
	local w = math.max(0.1 * ctx.scale, 0.16)
	local floor = at + UP * 0.08
	local turn = math.random() * math.pi * 2
	local lines: { { a: BasePart, b: BasePart, knee: Vector3, tip: Vector3 } } = {}
	local pieces: { BasePart } = {}
	for i = 1, count do
		local angle = turn + i * math.pi * 2 / count + (math.random() - 0.5) * 0.3
		local bend = angle + (math.random() - 0.5) * 1
		local knee = floor + Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach * (0.45 + 0.15 * math.random())
		local tip = knee + Vector3.new(math.cos(bend), 0, math.sin(bend)) * reach * 0.5
		local out = tip - floor
		if out.Magnitude > reach then
			tip = floor + out.Unit * reach
		end
		local a = VfxKit.part(ctx.root, color, Vector3.new(w, 0.05, 0.05), CFrame.new(floor))
		local b = VfxKit.part(ctx.root, color, Vector3.new(w * 0.7, 0.05, 0.05), CFrame.new(knee))
		table.insert(lines, { a = a, b = b, knee = knee, tip = tip })
		table.insert(pieces, a)
		table.insert(pieces, b)
	end
	local function lay(piece: BasePart, from: Vector3, to: Vector3, width: number)
		local length = (to - from).Magnitude
		if length < 0.05 then
			piece.Transparency = 1
			return
		end
		piece.Size = Vector3.new(width, 0.05, length)
		piece.CFrame = CFrame.lookAt((from + to) / 2, to)
	end
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local grow = 1 - (1 - math.min(alpha / 0.22, 1)) ^ 3
		local fade = math.clamp((alpha - 0.5) / 0.5, 0, 1)
		for _, line in lines do
			lay(line.a, floor, floor:Lerp(line.knee, math.min(grow * 2, 1)), w)
			lay(line.b, line.knee, line.knee:Lerp(line.tip, math.clamp(grow * 2 - 1, 0, 1)), w * 0.7)
			if line.a.Size.Z > 0.05 and grow > 0 then
				line.a.Transparency = 0.1 + 0.9 * fade
			end
			if grow > 0.5 then
				line.b.Transparency = 0.2 + 0.8 * fade
			end
		end
	end)
	retire(pieces, seconds + 0.05, false)
end

type VineOptions = {
	width: number,
	seconds: number, -- to grow its whole length
	hold: number, -- fully grown, before it withers
	wither: number, -- fading away
	segments: number?,
	leaves: number?,
	thorns: number?,
	tip: boolean?, -- a barbed thorn leads it, trailing light
}

-- A vine that grows along `path` (0 at its root, 1 at its tip) over `seconds`, thinning toward the tip, with leaves
-- and thorns along it; it holds, then withers. Returns its pieces.
local function vine(ctx: Context, path: (number) -> Vector3, o: VineOptions): { BasePart }
	local n = o.segments or SEGMENTS
	local start = path(0)
	local segs: { BasePart } = {}
	for i = 1, n do
		local seg =
			VfxKit.part(ctx.root, VINE, Vector3.new(0.05, o.width, o.width), CFrame.new(start), Enum.PartType.Cylinder)
		seg.Transparency = 1
		segs[i] = seg
	end
	type Sprig = { piece: BasePart, at: number, roll: number, tilt: number, length: number }
	local sprigs: { Sprig } = {}
	local leafCount = o.leaves or 0
	for k = 1, leafCount do
		local length = o.width * 5
		local shaded = k % 2 == 1
		local piece = leaf(ctx, length, if shaded then LEAF else ctx.color, CFrame.new(start), shaded)
		piece.Transparency = 1
		table.insert(sprigs, {
			piece = piece,
			at = (k - 0.4) / (leafCount + 0.2),
			roll = if shaded then -1.4 else 1.4,
			tilt = math.rad(40),
			length = length,
		})
	end
	local thornCount = o.thorns or 0
	for k = 1, thornCount do
		local length = o.width * 2.2
		local piece = VfxKit.mesh(ctx.root, "Shard", length / SHARD.Z, THORN, CFrame.new(start))
		piece.Transparency = 1
		table.insert(sprigs, {
			piece = piece,
			at = (k - 0.5) / thornCount,
			roll = k * 2.1,
			tilt = math.rad(75),
			length = length,
		})
	end
	local barb: BasePart? = nil
	if o.tip then
		local piece = VfxKit.mesh(ctx.root, "Shard", o.width * 3.2 / SHARD.Z, THORN, CFrame.new(start))
		LookKit.tipTrail(piece, ctx.glow, o.width * 1.6, 0.18, ctx.color)
		barb = piece
	end
	local total = o.seconds + o.hold + o.wither
	VfxKit.animate(ctx.root, total, function(alpha)
		local time = alpha * total
		local grown = 1 - (1 - math.min(time / math.max(o.seconds, 0.01), 1)) ^ 2
		local fade = math.clamp((time - o.seconds - o.hold) / math.max(o.wither, 0.01), 0, 1)
		for i, seg in segs do
			local u0 = (i - 1) / n
			if u0 >= grown then
				seg.Transparency = 1
			else
				span(seg, path(u0), path(math.min(i / n, grown)), o.width * (1 - 0.55 * u0))
				seg.Transparency = fade
			end
		end
		for _, sprig in sprigs do
			if sprig.at > grown then
				sprig.piece.Transparency = 1
			else
				sprig.piece.CFrame = LookKit.along(path, sprig.at, UP)
					* CFrame.Angles(0, 0, sprig.roll)
					* CFrame.Angles(sprig.tilt, 0, 0)
					* CFrame.new(0, 0, -sprig.length / 2)
				sprig.piece.Transparency = fade
			end
		end
		if barb then
			barb.CFrame = LookKit.along(path, math.max(grown, 0.001), UP)
			barb.Transparency = fade
		end
	end)
	local pieces = table.clone(segs)
	for _, sprig in sprigs do
		table.insert(pieces, sprig.piece)
	end
	if barb then
		table.insert(pieces, barb)
	end
	retire(pieces, total + 0.05, false)
	return pieces
end

-- `count` leaves that spiral up round `at` to `height` over `seconds`, fading at the top.
local function spiral(ctx: Context, at: Vector3, height: number, radius: number, count: number, seconds: number)
	local leaves: { BasePart } = {}
	for i = 1, count do
		leaves[i] = leaf(ctx, 0.95 * ctx.scale, if i % 2 == 0 then lit(ctx, 0.4) else ctx.color, CFrame.new(at))
	end
	local turn = math.random() * math.pi * 2
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local spin = if ctx.reduce then 0 else alpha * 7
		for i, piece in leaves do
			local angle = turn + spin + i * math.pi * 2 / count
			local p = at
				+ UP * height * alpha
				+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * (1 - 0.35 * alpha)
			piece.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(angle), 0.45, math.cos(angle)))
			piece.Transparency = math.clamp((alpha - 0.7) / 0.3, 0, 1)
		end
	end)
	retire(leaves, seconds + 0.05, false)
end

-- The cast every Verdant spell shares: pollen drifts into the hand, `count` leaves spiral up round the caster from
-- the dais to the hand, grass springs up round the dais's rim and a ring of light spreads over it.
local function cast(ctx: Context, count: number): (Vector3, number)
	local at = hand(ctx)
	local draw = math.max(ctx.cue.drawSeconds or 0, 0.2)
	gather(ctx, at, POLLEN, 6, draw)
	local leaves: { BasePart } = {}
	for i = 1, count do
		leaves[i] = leaf(ctx, 0.9 * ctx.scale, if i % 2 == 0 then lit(ctx, 0.4) else ctx.color, CFrame.new(ctx.ground))
	end
	local radius = 1.5 * ctx.scale
	VfxKit.animate(ctx.root, draw + 0.15, function(alpha)
		local spin = if ctx.reduce then 0 else alpha * 7
		for i, piece in leaves do
			local angle = spin + i * math.pi * 2 / count
			local p = ctx.ground:Lerp(at, 0.25 + 0.75 * alpha)
				+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * (1 - 0.75 * alpha)
			piece.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(angle), 0.5, math.cos(angle)))
			piece.Transparency = math.clamp((alpha - 0.85) / 0.15, 0, 1)
		end
	end)
	retire(leaves, draw + 0.2, false)
	VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.15), ctx.color, ctx.scale, 3.4 * ctx.scale, draw + 0.3)
	blades(ctx, ctx.ground, 7, DAIS_TOP - 0.3, 0.8 * ctx.scale, draw)
	task.delay(draw, function()
		VfxKit.flash(ctx.root, at, lit(ctx, 0.6), 0.8 * ctx.scale, 0.3, ctx.reduce)
	end)
	return at, draw
end

-- A seed of light sent from the caster's hand to the target over `seconds`. Returns how long until it lands (0 when
-- the caster is the target, so what it brings grows at once).
local function send(ctx: Context, seconds: number): number
	if not ctx.cue.fromId or ctx.cue.fromId == ctx.cue.toId then
		return 0
	end
	local from = hand(ctx)
	local to = ctx.to
	if (to - from).Magnitude < 1 then
		return 0
	end
	local seed =
		VfxKit.part(ctx.root, lit(ctx, 0.7), Vector3.one * 0.5 * ctx.scale, CFrame.new(from), Enum.PartType.Ball)
	VfxKit.trail(seed, ctx.glow, 0.4 * ctx.scale, 0.25, ctx.color)
	VfxKit.animate(ctx.root, seconds, function(alpha)
		local a = 1 - (1 - alpha) ^ 2
		seed.CFrame = CFrame.new(from:Lerp(to, a) + UP * math.sin(math.pi * a) * 1.6 * ctx.stage)
	end)
	task.delay(seconds, function()
		retire({ seed }, 0.3)
	end)
	return seconds
end

-- Verdant: Nature's Touch. A thorny vine whips out of the caster's hand and lashes the enemy: it coils round them,
-- cinches tight and bursts in thorns and torn leaves, and thorns spear up out of their dais.
local function coil(ctx: Context, s: number, hold: number)
	local body = stature(ctx)
	local wide, tight = 2.8 * ctx.stage, 1.25 * ctx.stage
	local width = 0.32 * s
	local n = 9
	local loops: { { BasePart } } = {}
	local tilts: { CFrame } = {}
	local pieces: { BasePart } = {}
	for k = 1, 3 do
		local loop = {}
		for i = 1, n do
			local seg =
				VfxKit.part(ctx.root, VINE, Vector3.new(0.05, width, width), CFrame.new(ctx.to), Enum.PartType.Cylinder)
			loop[i] = seg
			table.insert(pieces, seg)
		end
		loops[k] = loop
		local height = ctx.ground + UP * body * (0.05 + 0.3 * k)
		local lean = if k % 2 == 0 then -1 else 1
		tilts[k] = CFrame.new(height) * CFrame.Angles(math.rad(11 * lean), math.random() * math.pi, math.rad(-7 * lean))
	end
	local cinch = if ctx.reduce then 0.1 else 0.2
	local total = cinch + hold + 0.3
	VfxKit.animate(ctx.root, total, function(alpha)
		local time = alpha * total
		local ease = 1 - (1 - math.min(time / cinch, 1)) ^ 3
		local r = wide + (tight - wide) * ease
		local fade = math.clamp((time - cinch - hold) / 0.3, 0, 1)
		for k, loop in loops do
			local frame = tilts[k]
			for i, seg in loop do
				local a0, a1 = (i - 1) / n * math.pi * 2, i / n * math.pi * 2
				span(
					seg,
					frame * Vector3.new(math.cos(a0) * r, 0, math.sin(a0) * r),
					frame * Vector3.new(math.cos(a1) * r, 0, math.sin(a1) * r),
					width
				)
				seg.Transparency = fade
			end
		end
	end)
	retire(pieces, total + 0.05, false)
	return cinch
end

looks.NaturesTouch = {
	school = "Verdant",
	life = 2.4,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 4)
			-- A tendril curls up out of the dais into the hand.
			local start = ctx.ground + UP * 0.1
			local radius = 1.1 * ctx.scale
			local turn = math.random() * math.pi * 2
			vine(ctx, function(u: number): Vector3
				local angle = turn + u * math.pi * 3
				return start:Lerp(at, u) + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * (1 - u)
			end, {
				width = 0.2 * ctx.scale,
				seconds = draw * 0.8,
				hold = draw * 0.2,
				wither = 0.3,
				leaves = 2,
				thorns = 3,
			})
		end,
		Projectile = function(ctx)
			local from = hand(ctx)
			local to = ctx.to
			local across = (to - from):Cross(UP)
			local side = if across.Magnitude > 1e-3 then across.Unit else Vector3.xAxis
			local lift = 2.2 * ctx.stage
			local sway = 1.2 * ctx.stage * (if math.random() < 0.5 then -1 else 1)
			vine(ctx, function(u: number): Vector3
				return from:Lerp(to, u)
					+ UP * math.sin(math.pi * u) * lift
					+ side * math.sin(math.pi * 2 * u) * sway * (1 - u)
			end, {
				width = 0.3 * ctx.scale,
				seconds = ctx.cue.duration,
				hold = 0.2,
				wither = 0.3,
				segments = 14,
				leaves = 4,
				thorns = 5,
				tip = true,
			})
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxWindBurst", ctx.to, 0.8)
			local cinch = coil(ctx, s, 0.35)
			thicket(ctx, ctx.ground, 6, 1.7 * s, DAIS_TOP - 0.4, 0.55)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 6 * s, 0.4)
			pool(ctx, ctx.ground, DAIS_TOP, 1.6, { lit(ctx, 0.3), ctx.color, MOSS }, 0.35)
			task.delay(cinch, function()
				-- Cinched tight, it bursts in thorns and torn leaves.
				debris(ctx, ctx.to, 8, "Shard", 0.7 * s, { THORN, VINE }, 4.5 * s)
				debris(ctx, ctx.to, 6, "Petal", 0.8 * s, { ctx.color, lit(ctx, 0.4) }, 5 * s)
				VfxKit.flash(ctx.root, ctx.to, lit(ctx, 0.5), 1.3 * s, 0.25, ctx.reduce)
				VfxKit.ring(ctx.root, facing(ctx, ctx.to), lit(ctx, 0.4), 0.8, 4.5 * s, 0.3)
				burst(ctx, CFrame.new(ctx.to), ctx.color, {
					count = ctx.count(16),
					speed = NumberRange.new(5, 10),
					size = 0.3,
					life = 0.7,
					drag = 3,
					spin = 200,
					fade = LEAF,
				})
				VfxKit.shake(0.25 * ctx.power, 0.25, ctx.reduce)
			end)
			afterglow(ctx, ctx.to, ctx.color, 10, 1.6, 0.9, true)
		end,
	},
}

-- Verdant: Bloom. A seed wrapped in petals drifts to the ally, and a great flower opens under them: grass springs up
-- round it, light pours up through it and pollen hangs in the air.
looks.Bloom = {
	school = "Verdant",
	life = 3,
	beats = {
		Rune = function(ctx)
			cast(ctx, 4)
			pollen(ctx, ctx.ground + UP * 0.5, 10, 40)
		end,
		Projectile = function(ctx)
			local seed = VfxKit.part(
				ctx.root,
				ctx.glow:Lerp(WHITE, 0.4),
				Vector3.one * 0.7 * ctx.scale,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			VfxKit.trail(seed, ctx.glow, 0.7 * ctx.scale, 0.4, ctx.color)
			local bud = petals(ctx, CFrame.new(ctx.from), 4, 0.6 * ctx.scale, ctx.color, 0)
			LookKit.light(seed, ctx.glow, 8 * ctx.scale, 1.5)
			local drift = stream(ctx, seed, POLLEN, 30, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 0.18,
				life = 0.8,
				drag = 2,
				fade = ctx.glow,
			})
			fly(ctx, 2.2, function(frame, alpha)
				seed.CFrame = frame
				hingePetals(
					bud,
					CFrame.new(frame.Position - UP * 0.3 * ctx.scale)
						* CFrame.Angles(0, if ctx.reduce then 0 else alpha * 10, 0),
					0.6 * ctx.scale,
					math.rad(70)
				)
			end)
			task.delay(ctx.cue.duration, function()
				drift.Enabled = false
				seed.Transparency = 1
				for _, petal in bud do
					petal.Transparency = 1
				end
			end)
		end,
		Heal = function(ctx)
			local s = ctx.scale
			local center = CFrame.new(ctx.ground + UP * 0.2)
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 0.85)
			local outer = petals(ctx, center, 8, 1.7 * s, ctx.color, 0)
			local inner = petals(ctx, center, 6, 1.15 * s, ctx.glow, math.pi / 6)
			local pistil = VfxKit.part(ctx.root, POLLEN, Vector3.one * 0.4, center, Enum.PartType.Ball)
			VfxKit.tween(pistil, 0.5, { Size = Vector3.one * 1.3 * s }, Enum.EasingStyle.Back)
			local opening = if ctx.reduce then 0.2 else 0.55
			VfxKit.animate(ctx.root, opening, function(alpha)
				local ease = 1 - (1 - alpha) ^ 3
				hingePetals(outer, center, 1.7 * s, math.rad(80 - 62 * ease))
				hingePetals(inner, center, 1.15 * s, math.rad(85 - 45 * ease))
			end)
			VfxKit.ring(ctx.root, center, ctx.glow, 1, 5.5 * s, 0.8)
			blades(ctx, ctx.ground, 9, DAIS_TOP - 0.2, 0.9 * s, 0.9)
			pool(ctx, ctx.ground, DAIS_TOP, 1.8, { lit(ctx, 0.5), ctx.color, MOSS }, 0.4)
			task.delay(opening, function()
				burst(ctx, center, ctx.glow:Lerp(POLLEN, 0.4), {
					count = ctx.count(math.floor(30 * ctx.power)),
					speed = NumberRange.new(3, 7),
					size = 0.35,
					life = 1.3,
					accel = UP * 5,
					spread = 35,
					drag = 1,
				})
				pollen(ctx, center.Position + UP, 12, 60)
				local column = VfxKit.part(
					ctx.root,
					ctx.glow,
					Vector3.new(0.5, 1.4 * s, 1.4 * s),
					center * CFrame.new(0, 0.25, 0) * FLAT,
					Enum.PartType.Cylinder
				)
				column.Transparency = 0.65
				VfxKit.tween(column, 0.9, {
					Size = Vector3.new(9 * s, 1.2 * s, 1.2 * s),
					CFrame = center * CFrame.new(0, 4.5 * s, 0) * FLAT,
					Transparency = 1,
				})
				retire({ column }, 0.95, false)
				for _, petal in outer do
					VfxKit.tween(petal, 0.8, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
				for _, petal in inner do
					VfxKit.tween(petal, 0.7, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
				VfxKit.tween(pistil, 0.7, { Transparency = 1 })
				-- Petals fall back down round the ally as the flower lets go.
				burst(ctx, CFrame.new(ctx.to + UP * 2 * ctx.stage), BLOSSOM, {
					count = ctx.count(12),
					speed = NumberRange.new(1, 3),
					size = 0.35,
					life = 1.6,
					drag = 2,
					accel = -UP * 1.5,
					spin = 160,
					fade = ctx.glow,
				})
			end)
			afterglow(ctx, center.Position + UP, lit(ctx, 0.4), 14, 2, 1.4, true)
		end,
	},
}

-- Verdant: Renewal. Three seeds circle the hand (one for each round of regrowth) and fly to the ally in a braid;
-- they plant themselves round the dais and sprout into saplings while leaves spiral up round the ally.
local function sapling(ctx: Context, at: Vector3, height: number, wait: number, seconds: number)
	local width = math.max(0.12 * ctx.scale, 0.18)
	local lean = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 0.35
	local top = at + (UP + lean).Unit * height
	local stem = stick(ctx, VINE, width, at, at + UP * 0.05)
	local leafLength = 0.85 * ctx.scale
	local leaves = {
		leaf(ctx, leafLength, ctx.color, CFrame.new(at)),
		leaf(ctx, leafLength, LEAF, CFrame.new(at), true),
	}
	local bud = VfxKit.part(ctx.root, lit(ctx, 0.7), Vector3.one * 0.3 * ctx.scale, CFrame.new(at), Enum.PartType.Ball)
	local pieces = { stem, leaves[1], leaves[2], bud }
	for _, piece in pieces do
		piece.Transparency = 1
	end
	local turn = math.random() * math.pi
	local grow = if ctx.reduce then 0.15 else 0.4
	local life = seconds - wait
	task.delay(wait, function()
		VfxKit.animate(ctx.root, life, function(alpha)
			local time = alpha * life
			local g = 1 - (1 - math.min(time / grow, 1)) ^ 3
			local fade = math.clamp((time - life + 0.4) / 0.4, 0, 1)
			local tip = at:Lerp(top, g)
			span(stem, at, tip, width)
			stem.Transparency = fade
			local open = math.clamp((time - grow * 0.6) / 0.3, 0, 1)
			for k, piece in leaves do
				local yaw = turn + (if k == 1 then 0 else math.pi)
				piece.CFrame = CFrame.new(tip)
					* CFrame.Angles(0, yaw, 0)
					* CFrame.Angles(math.rad(80 - 60 * open), 0, 0)
					* CFrame.new(0, 0, -leafLength / 2)
				piece.Transparency = if open > 0 then fade else 1
			end
			bud.CFrame = CFrame.new(tip + UP * 0.1 * ctx.scale)
			bud.Transparency = if g > 0.5 then 0.1 + 0.9 * fade else 1
		end)
	end)
	retire(pieces, seconds + 0.05, false)
end

looks.Renewal = {
	school = "Verdant",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 3)
			local seeds: { BasePart } = {}
			for i = 1, 3 do
				seeds[i] = VfxKit.part(
					ctx.root,
					lit(ctx, 0.6),
					Vector3.one * 0.35 * ctx.scale,
					CFrame.new(at),
					Enum.PartType.Ball
				)
				seeds[i].Transparency = 1
			end
			VfxKit.animate(ctx.root, draw + 0.1, function(alpha)
				local spin = if ctx.reduce then 0 else alpha * 9
				for i, seed in seeds do
					local angle = spin + i * math.pi * 2 / 3
					seed.CFrame = CFrame.new(
						at + Vector3.new(math.cos(angle), math.sin(angle * 2) * 0.25, math.sin(angle)) * 0.9 * ctx.scale
					)
					seed.Transparency = math.max(0, 1 - alpha * 3)
				end
			end)
			retire(seeds, draw + 0.15, false)
		end,
		Projectile = function(ctx)
			local seconds = ctx.cue.duration
			local seeds: { BasePart } = {}
			for i = 1, 3 do
				local seed = VfxKit.part(
					ctx.root,
					lit(ctx, 0.6),
					Vector3.one * 0.42 * ctx.scale,
					CFrame.new(ctx.from),
					Enum.PartType.Ball
				)
				VfxKit.trail(seed, ctx.color, 0.35 * ctx.scale, 0.3, LEAF)
				seeds[i] = seed
			end
			LookKit.light(seeds[1], ctx.color, 8 * ctx.scale, 1.5)
			fly(ctx, 2 * ctx.stage, function(frame, alpha)
				local r = 0.9 * ctx.scale * math.sin(math.pi * alpha) + 0.1
				local spin = if ctx.reduce then 0 else alpha * 14
				for i, seed in seeds do
					local angle = spin + i * math.pi * 2 / 3
					seed.CFrame = frame * CFrame.new(math.cos(angle) * r, math.sin(angle) * r, 0)
				end
			end)
			task.delay(seconds, function()
				retire(seeds, 0.3)
			end)
		end,
		Status = function(ctx)
			local s = ctx.scale
			local body = stature(ctx)
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 0.9)
			local turn = math.random() * math.pi * 2
			for i = 1, 3 do
				local angle = turn + i * math.pi * 2 / 3
				local spot = ctx.ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (DAIS_TOP - 0.6)
				VfxKit.flash(ctx.root, spot + UP * 0.2, lit(ctx, 0.6), 0.8 * s, 0.25, ctx.reduce)
				sapling(ctx, spot, 1.5 * s, (i - 1) * 0.1, 1.9)
			end
			spiral(ctx, ctx.ground, body * 1.6, 1.3 * ctx.stage, 3, 1.1)
			climb(ctx, ctx.ground + UP * 0.2, ctx.color, 2.4 * s, body * 1.4, 0.8)
			task.delay(0.2, function()
				climb(ctx, ctx.ground + UP * 0.2, lit(ctx, 0.6), 2 * s, body * 1.4, 0.8)
			end)
			pool(ctx, ctx.ground, DAIS_TOP, 1.9, { lit(ctx, 0.4), ctx.color, MOSS }, 0.55)
			pollen(ctx, ctx.ground + UP * 0.5, 14)
			afterglow(ctx, ctx.to, ctx.color, 12, 1.6, 1.5, true)
		end,
	},
}

-- Verdant: Life Bond. Two vines braid up round the caster; a seed flies to the ally and vines weave a dome of leaves
-- round them with a blossom at its top (the shield); then a vine grows out from each of them and they knot together
-- in a flower midway, light running both ways along it (the bond).
local function pulse(ctx: Context, curve: (number) -> Vector3, from: number, to: number, seconds: number)
	local mote = VfxKit.part(
		ctx.root,
		lit(ctx, 0.75),
		Vector3.one * 0.45 * ctx.scale,
		CFrame.new(curve(from)),
		Enum.PartType.Ball
	)
	VfxKit.trail(mote, ctx.glow, 0.35 * ctx.scale, 0.25, ctx.color)
	VfxKit.animate(ctx.root, seconds, function(alpha)
		mote.CFrame = CFrame.new(curve(from + (to - from) * alpha))
	end)
	task.delay(seconds, function()
		retire({ mote }, 0.3)
	end)
end

looks.LifeBond = {
	school = "Verdant",
	life = 2.6,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 3)
			local radius = 1.2 * ctx.scale
			for k = 0, 1 do
				local phase = k * math.pi
				vine(ctx, function(u: number): Vector3
					local angle = phase + u * math.pi * 2.5
					return ctx.ground:Lerp(at, u)
						+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * (1 - 0.8 * u)
				end, {
					width = 0.17 * ctx.scale,
					seconds = draw * 0.85,
					hold = draw * 0.15 + 0.1,
					wither = 0.25,
					segments = 10,
					leaves = 2,
				})
			end
		end,
		Shield = function(ctx)
			local wait = send(ctx, 0.22)
			local body = stature(ctx)
			local apex = ctx.ground + UP * body * 1.75
			local r = DAIS_TOP - 0.25
			local s = ctx.scale
			local turn = math.random() * math.pi * 2
			task.delay(wait, function()
				for i = 1, 6 do
					local angle = turn + i * math.pi / 3
					local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
					local base = ctx.ground + out * r + UP * 0.05
					local bend = ctx.ground + out * r * 1.15 + UP * body * 1.3
					vine(ctx, function(u: number): Vector3
						local v = 1 - u
						return base * v * v + bend * 2 * v * u + apex * u * u
					end, {
						width = 0.2 * s,
						seconds = if ctx.reduce then 0.15 else 0.35,
						hold = 0.6,
						wither = 0.35,
						segments = 7,
						leaves = 1,
					})
				end
				-- A dome of green light inside the vines: a tall ellipsoid whose lower half sinks into the dais.
				local shell = VfxKit.part(ctx.root, ctx.color, Vector3.one * 0.6, CFrame.new(ctx.ground))
				local round = Instance.new("SpecialMesh")
				round.MeshType = Enum.MeshType.Sphere
				round.Parent = shell
				shell.Transparency = 0.85
				VfxKit.tween(shell, 0.35, { Size = Vector3.new(r * 2, body * 3.5, r * 2), Transparency = 0.72 })
				task.delay(0.9, function()
					VfxKit.tween(shell, 0.35, { Transparency = 1 })
				end)
				retire({ shell }, 1.3, false)
				flower(ctx, CFrame.new(apex), 5, 0.75 * s, BLOSSOM, 0.3, 1.25)
			end)
			task.delay(wait + 0.35, function()
				VfxKit.flash(ctx.root, ctx.ground + UP * body, lit(ctx, 0.5), body * 0.7, 0.3, ctx.reduce)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, r, r * 1.9, 0.4)
				pollen(ctx, apex, 12)
			end)
			pool(ctx, ctx.ground, DAIS_TOP, 1.8, { lit(ctx, 0.4), ctx.color, MOSS }, 0.4)
			afterglow(ctx, ctx.ground + UP * body, ctx.color, 12, 1.8, 1.5, true)
		end,
		Status = function(ctx)
			local s = ctx.scale
			local from = ctx.from
			if not ctx.cue.fromId or ctx.cue.fromId == ctx.cue.toId or (ctx.to - from).Magnitude < 1 then
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 4 * s, 0.4)
				return
			end
			local control = (from + ctx.to) / 2 + UP * 3 * ctx.stage
			local function curve(u: number): Vector3
				local v = 1 - u
				return from * v * v + control * 2 * v * u + ctx.to * u * u
			end
			local grow = if ctx.reduce then 0.15 else 0.35
			local options: VineOptions =
				{ width = 0.2 * s, seconds = grow, hold = 0.6, wither = 0.35, segments = 8, leaves = 2 }
			vine(ctx, function(u: number): Vector3
				return curve(u * 0.5)
			end, options)
			vine(ctx, function(u: number): Vector3
				return curve(1 - u * 0.5)
			end, options)
			task.delay(grow, function()
				-- They meet: a blossom opens where they knot, and light runs both ways along the bond.
				local knot = curve(0.5)
				flower(ctx, facing(ctx, knot), 5, 0.7 * s, BLOSSOM, 0, 0.9)
				VfxKit.flash(ctx.root, knot, lit(ctx, 0.6), 0.8 * s, 0.25, ctx.reduce) -- small: the blossom is the moment
				VfxKit.sound(ctx.root, "SfxBloom", knot, 1.4)
				pulse(ctx, curve, 0.5, 0, 0.35)
				pulse(ctx, curve, 0.5, 1, 0.35)
				pollen(ctx, knot, 10, 180)
			end)
			task.delay(grow + 0.35, function()
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 4 * s, 0.4)
				local home = ArenaView.groundPoint(ctx.view, ctx.cue.fromId :: string)
				if home then
					VfxKit.ring(ctx.root, CFrame.new(home + UP * 0.2), ctx.color, 1, 4 * s, 0.4)
				end
			end)
		end,
	},
}

-- Verdant: Sanctuary. A canopy of glowing leaves spreads over the caster's side as the rune is drawn and lets down
-- warm light; a shaft of sunlight falls through it onto each ally in turn, where flowers open round their dais and
-- pollen rises.
local function overTeam(ctx: Context): (Vector3, number, number)
	local sum, count = Vector3.zero, 0
	local low, high = ctx.to, ctx.to
	for _, id in LookKit.teamOf(ctx) do
		local at = ArenaView.aimPoint(ctx.view, id)
		if at then
			sum += at
			count += 1
			low, high = low:Min(at), high:Max(at)
		end
	end
	local center = if count > 0 then sum / count else ctx.to
	return center + UP * CANOPY_HEIGHT, math.max((high - low).Magnitude + 6, 8), math.max(count, 1)
end

local function canopy(ctx: Context, center: Vector3, width: number, grow: number, stay: number)
	local outer, inner = 12, 7
	local reach = width * 0.5
	type Bough = { piece: BasePart, home: CFrame }
	local boughs: { Bough } = {}
	local spin0 = math.random() * math.pi * 2
	for i = 1, outer + inner do
		local ring = if i <= outer then 1 else 2
		local count = if ring == 1 then outer else inner
		local k = if ring == 1 then i else i - outer
		local angle = spin0 + k * math.pi * 2 / count + (if ring == 2 then math.pi / count else 0)
		local length = (if ring == 1 then 3 else 2.4) * ctx.stage
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local base = out * reach * (if ring == 1 then 0.4 else 0.1) + UP * (if ring == 2 then 0.5 else 0)
		local dir = (out - UP * (if ring == 1 then 0.35 else 0.12)).Unit
		local middle = base + dir * length / 2
		local shaded = i % 3 == 0
		local piece = leaf(ctx, length, if shaded then LEAF else lit(ctx, (i % 2) * 0.25), CFrame.new(center), shaded)
		piece.Transparency = 1
		table.insert(boughs, { piece = piece, home = CFrame.lookAt(middle, middle + dir) })
	end
	local holder = VfxKit.part(ctx.root, ctx.color, Vector3.new(width, 0.5, width * 0.6), CFrame.new(center))
	holder.Transparency = 1
	local light = LookKit.light(holder, POLLEN, 22, 0)
	local fall = stream(ctx, holder, ctx.color, 10, {
		count = 0,
		speed = NumberRange.new(0.2, 0.6),
		size = 0.3,
		life = 2.2,
		drag = 1,
		accel = -UP * 1.2,
		spin = 160,
		fade = LEAF,
	})
	local total = stay + 0.6
	VfxKit.animate(ctx.root, total, function(alpha)
		local time = alpha * total
		local g = 1 - (1 - math.min(time / grow, 1)) ^ 3
		local fade = math.clamp((time - stay) / 0.6, 0, 1)
		local turn = if ctx.reduce then 0 else time * 0.25
		local frame = CFrame.new(center) * CFrame.Angles(0, turn, 0)
		for _, bough in boughs do
			local home = bough.home
			bough.piece.CFrame = frame * CFrame.new(home.Position * (0.3 + 0.7 * g)) * home.Rotation
			bough.piece.Transparency = if g > 0 then 0.15 + 0.85 * math.max(fade, 1 - g) else 1
		end
		light.Brightness = 1.6 * g * (1 - fade)
	end)
	task.delay(stay, function()
		fall.Enabled = false
	end)
	local pieces = { holder }
	for _, bough in boughs do
		table.insert(pieces, bough.piece)
	end
	retire(pieces, total + 2.3, false)
end

looks.Sanctuary = {
	school = "Verdant",
	life = 4.2,
	beats = {
		Rune = function(ctx)
			local _, draw = cast(ctx, 5)
			local center, width, allies = overTeam(ctx)
			local timing = EffectPlan.Timing
			local stay = draw + timing.AfterHeal * (allies - 1) + timing.HealSeconds
			canopy(ctx, center, width, draw, stay)
			task.delay(draw * 0.6, function()
				VfxKit.sound(ctx.root, "SfxBloom", center, 0.8)
			end)
		end,
		Heal = function(ctx)
			local s = ctx.scale
			local body = stature(ctx)
			local top = ctx.to + UP * (CANOPY_HEIGHT - 0.5)
			local length = top.Y - ctx.ground.Y
			local middle = CFrame.new(ctx.ground.X, ctx.ground.Y + length / 2, ctx.ground.Z) * FLAT
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 1.1)
			-- A shaft of sunlight through the canopy.
			local shaft = VfxKit.part(
				ctx.root,
				POLLEN:Lerp(ctx.glow, 0.5),
				Vector3.new(length, 0.4 * s, 0.4 * s),
				middle,
				Enum.PartType.Cylinder
			)
			shaft.Transparency = 0.72
			VfxKit.tween(shaft, 0.25, { Size = Vector3.new(length, 1.5 * s, 1.5 * s) }, Enum.EasingStyle.Quart)
			task.delay(0.4, function()
				VfxKit.tween(shaft, 0.6, { Transparency = 1, Size = Vector3.new(length, 0.9 * s, 0.9 * s) })
			end)
			retire({ shaft }, 1.05, false)
			-- Flowers open round the dais.
			local turn = math.random() * math.pi * 2
			for i = 1, 5 do
				local angle = turn + i * math.pi * 2 / 5
				local spot = ctx.ground
					+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * (DAIS_TOP - 0.5)
					+ UP * 0.15
				flower(ctx, CFrame.new(spot), 4, 0.55 * s, if i % 2 == 0 then BLOSSOM else POLLEN, 0.08 + i * 0.04, 1.5)
			end
			climb(ctx, ctx.ground + UP * 0.2, lit(ctx, 0.4), 2.2 * s, body * 1.3, 0.7)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 4.5 * s, 0.5)
			pollen(ctx, ctx.ground + UP * 0.4, 16)
			afterglow(ctx, ctx.to, POLLEN, 12, 1.5, 1.2, true)
		end,
	},
}

-- Verdant: Ancient Guardian. A treant of living wood rises out of the ground behind the enemy as the rune is drawn
-- (a gnarled trunk on spreading roots, a bark face with eyes and mouth of green fire, a crown of leaves and antler
-- boughs), raises its great arm and brings its fist down on them: splinters, torn leaves and dust fly, roots spear up
-- round the dais and cracks of green light split it. Then the treant sinks back into the ground.
local function guardianFrame(ctx: Context): (CFrame, number)
	local ground = ArenaView.groundPoint(ctx.view, ctx.cue.toId) or (ctx.to - UP * 3)
	local away = Vector3.new(ctx.to.X - ctx.from.X, 0, ctx.to.Z - ctx.from.Z)
	away = if away.Magnitude > 1e-3 then away.Unit else Vector3.zAxis
	local base = ground - UP * ArenaBlueprint.DaisHeight + away * (DAIS_TOP + GUARDIAN_BACK * ctx.stage)
	return CFrame.lookAt(base, base - away), GUARDIAN_HEIGHT * ctx.stage
end

-- Its striking shoulder and the raised arm's direction, both in the treant's own frame.
local function shoulderOf(ctx: Context, height: number): (Vector3, Vector3)
	return Vector3.new(2.3 * ctx.stage, 0.74 * height, -0.4 * ctx.stage), Vector3.new(0.25, 1, 0.3).Unit
end

-- A cylinder between two points in the treant's frame, as its home there.
local function limb(a: Vector3, b: Vector3): (CFrame, number)
	return CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), (b - a).Magnitude
end

local function guardian(ctx: Context, rise: number, swing: number, stay: number)
	local frame, height = guardianFrame(ctx)
	local s, h = ctx.stage, height
	type Piece = { part: BasePart, home: CFrame }
	local body: { Piece } = {}
	local function place(part: BasePart, home: CFrame): BasePart
		table.insert(body, { part = part, home = home })
		part.CFrame = frame * CFrame.new(0, -h * 1.1, 0) * home
		return part
	end
	local function wood(size: Vector3, home: CFrame, shape: Enum.PartType?, color: Color3?): BasePart
		local part = VfxKit.part(ctx.root, color or BARK, size, frame, shape)
		part.Material = Enum.Material.Wood
		return place(part, home)
	end
	local function bough(a: Vector3, b: Vector3, width: number, color: Color3?): BasePart
		local home, length = limb(a, b)
		return wood(Vector3.new(length, width, width), home, Enum.PartType.Cylinder, color)
	end
	-- Leaves on it: glowing emerald now and then, the rest leaf and moss lit by the arena.
	local function foliage(at: Vector3, dir: Vector3, length: number, k: number)
		local color = if k % 3 == 0 then ctx.color elseif k % 3 == 1 then LEAF else MOSS
		local middle = at + dir.Unit * length / 2
		place(leaf(ctx, length, color, frame, k % 3 ~= 0), CFrame.lookAt(middle, middle + dir))
	end
	-- Roots splay out round the foot.
	for i = 1, 5 do
		local angle = i * math.pi * 2 / 5 + 0.3
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		bough(out * 0.8 * s + UP * 1.6 * s, out * 3.6 * s - UP * 0.4 * s, 1.1 * s)
	end
	-- A gnarled trunk leaning into the blow, broad shoulders, and a head grown out of the wood.
	bough(Vector3.zero, Vector3.new(0, 0.6 * h, -0.2 * s), 3.2 * s)
	bough(Vector3.new(0, 0.5 * h, -0.15 * s), Vector3.new(0, 0.8 * h, -0.6 * s), 2.7 * s)
	bough(Vector3.new(-2.3 * s, 0.74 * h, -0.4 * s), Vector3.new(2.3 * s, 0.74 * h, -0.4 * s), 1.7 * s)
	bough(Vector3.new(0, 0.79 * h, -0.65 * s), Vector3.new(0, 0.92 * h, -0.7 * s), 2.3 * s)
	wood(Vector3.one * 2.3 * s, CFrame.new(0, 0.92 * h, -0.7 * s), Enum.PartType.Ball)
	-- A heavy brow over slanted eyes of green fire, and a beard of moss.
	bough(
		Vector3.new(-1.15 * s, 0.895 * h, -1.7 * s),
		Vector3.new(1.15 * s, 0.895 * h, -1.7 * s),
		0.6 * s,
		BARK:Lerp(Color3.new(), 0.25)
	)
	local fire = lit(ctx, 0.15)
	local eyes: { BasePart } = {}
	for k = -1, 1, 2 do
		local eye = VfxKit.part(ctx.root, fire, Vector3.new(0.8 * s, 0.26 * s, 0.25), frame)
		place(eye, CFrame.new(k * 0.55 * s, 0.868 * h, -1.88 * s) * CFrame.Angles(0, 0, math.rad(-14 * k)))
		table.insert(eyes, eye)
	end
	LookKit.light(eyes[1], ctx.color, 14, 2)
	for k = 1, 5 do
		local x = (k - 3) * 0.38 * s
		foliage(Vector3.new(x, 0.83 * h, -1.75 * s), Vector3.new(x * 0.15, -1, -0.3), (1.5 + 0.5 * (k % 2)) * s, k)
	end
	-- A crown of leaves, and antler boughs in leaf.
	local crown = Vector3.new(0, 0.97 * h, -0.6 * s)
	for k = 1, 14 do
		local outer = k <= 8
		local angle = if outer then k * math.pi / 4 else k * math.pi / 3 + 0.4
		local dir = if outer
			then Vector3.new(math.cos(angle), 0.45, math.sin(angle))
			else Vector3.new(math.cos(angle) * 0.45, 1, math.sin(angle) * 0.45)
		foliage(crown, dir, (if outer then 3.4 else 2.6) * s, k)
	end
	for k = -1, 1, 2 do
		local base = Vector3.new(k * 0.9 * s, 0.93 * h, -0.5 * s)
		local tip = Vector3.new(k * 3.4 * s, 1.07 * h, 0.2 * s)
		local fork = Vector3.new(k * 2.6 * s, 1.13 * h, -0.8 * s)
		bough(base, tip, 0.55 * s)
		bough(base:Lerp(tip, 0.5), fork, 0.38 * s)
		foliage(tip, Vector3.new(k, 0.6, 0.2), 2.2 * s, k + 3)
		foliage(fork, Vector3.new(k * 0.5, 1, -0.4), 1.8 * s, k + 4)
	end
	-- The hanging arm with its twig fingers, moss on the shoulders, and the striking arm raised (the Strike beat
	-- swings it down in its place).
	local hang = Vector3.new(-2.3 * s, 0.74 * h, -0.4 * s)
	local elbow = Vector3.new(-3.1 * s, 0.5 * h, -1.3 * s)
	local paw = Vector3.new(-2.8 * s, 0.3 * h, -2.2 * s)
	bough(hang, elbow, 1.3 * s)
	bough(elbow, paw, 1.1 * s)
	wood(Vector3.one * 1.6 * s, CFrame.new(paw), Enum.PartType.Ball)
	for k = -1, 1 do
		local twig = VfxKit.mesh(ctx.root, "Shard", 1.6 * s / SHARD.Z, BARK, frame)
		twig.Material = Enum.Material.Wood
		local finger = paw + Vector3.new(k * 0.45 * s, -0.5 * s, -0.3 * s)
		place(twig, CFrame.lookAt(finger, finger + Vector3.new(k * 0.3, -1, -0.4)))
	end
	for k = -1, 1, 2 do
		foliage(Vector3.new(k * 2 * s, 0.77 * h, -0.4 * s), Vector3.new(k, 0.25, -0.3), 1.8 * s, k + 3)
	end
	local shoulder, raised = shoulderOf(ctx, h)
	local reach = (frame:PointToObjectSpace(ctx.to) - shoulder).Magnitude * 0.9
	local arm = {
		bough(shoulder, shoulder + raised * reach, 1.3 * s),
		wood(Vector3.one * 2 * s, CFrame.new(shoulder + raised * reach), Enum.PartType.Ball),
	}
	for _, eye in eyes do
		eye.Transparency = 1
	end
	local gone: { [BasePart]: boolean } = {}
	-- It rises out of the ground, stands through the blow, and sinks back.
	local sink = 0.7
	local total = stay + sink
	VfxKit.animate(ctx.root, total, function(alpha)
		local time = alpha * total
		local up = 1 - (1 - math.min(time / rise, 1)) ^ 3
		local down = math.clamp((time - stay) / sink, 0, 1)
		local lift = h * 1.1 * ((1 - up) + down * down)
		local sway = if ctx.reduce then 0 else math.sin(time * 2.2) * math.rad(1.5)
		local at = frame * CFrame.new(0, -lift, 0) * CFrame.Angles(sway, 0, 0)
		for _, piece in body do
			piece.part.CFrame = at * piece.home
			if down > 0.6 and not gone[piece.part] then
				piece.part.Transparency = (down - 0.6) / 0.4
			end
		end
	end)
	task.delay(rise * 0.75, function()
		for _, eye in eyes do
			eye.Transparency = 0
		end
		VfxKit.flash(ctx.root, frame * Vector3.new(0, 0.87 * h, -1.9 * s), fire, 1.6 * s, 0.3, ctx.reduce)
	end)
	task.delay(swing, function()
		for _, piece in arm do
			gone[piece] = true
			piece.Transparency = 1
		end
	end)
	local floor = frame.Position
	haze(burst(ctx, CFrame.new(floor + UP * 0.5), DUST, {
		count = ctx.count(14),
		speed = NumberRange.new(4, 9),
		size = 2,
		life = 1.4,
		texture = T.Smoke,
		glow = 0,
		spread = 80,
		drag = 2,
	}))
	cracks(ctx, floor, 7, 5 * s, rise + 1.2, lit(ctx, 0.3))
	local pieces: { BasePart } = {}
	for _, piece in body do
		table.insert(pieces, piece.part)
	end
	retire(pieces, total + 0.05, false)
end

looks.AncientGuardian = {
	school = "Verdant",
	life = 3.8,
	beats = {
		Rune = function(ctx)
			local _, draw = cast(ctx, 5)
			-- The Strike beat swings its own arm when the rune is done (at once with reduce motion's quick rune).
			local swing = if (ctx.cue.drawSeconds or 0) > 0 then draw else EffectPlan.Timing.RuneQuickSeconds
			guardian(ctx, draw, swing, swing + 1.2)
			local frame = guardianFrame(ctx)
			VfxKit.sound(ctx.root, "SfxEmberBlast", frame.Position, 0.4)
			VfxKit.shake(0.12, draw, ctx.reduce)
		end,
		Strike = function(ctx)
			local seconds = ctx.cue.duration
			local frame, height = guardianFrame(ctx)
			local s = ctx.stage
			local shoulderHere, raisedHere = shoulderOf(ctx, height)
			local shoulder = frame * shoulderHere
			local raised = frame:VectorToWorldSpace(raisedHere)
			local toward = ctx.to - shoulder
			local down = toward.Unit
			local reach = toward.Magnitude * 0.9
			local arm = VfxKit.part(
				ctx.root,
				BARK,
				Vector3.new(0.05, 1.3 * s, 1.3 * s),
				CFrame.new(shoulder),
				Enum.PartType.Cylinder
			)
			arm.Material = Enum.Material.Wood
			local fist = VfxKit.part(ctx.root, BARK, Vector3.one * 2 * s, CFrame.new(shoulder), Enum.PartType.Ball)
			fist.Material = Enum.Material.Wood
			local knuckles: { BasePart } = {}
			for k = 1, 3 do
				local twig = VfxKit.mesh(ctx.root, "Shard", 1.2 * s / SHARD.Z * 1.6, BARK, CFrame.new(shoulder))
				twig.Material = Enum.Material.Wood
				knuckles[k] = twig
			end
			local trail = VfxKit.trail(fist, ctx.glow, 1.4 * s, 0.2, ctx.color)
			local hold, lift = 0.35, 0.4
			local total = seconds + hold + lift
			VfxKit.animate(ctx.root, total, function(alpha)
				local time = alpha * total
				local swing = math.min(time / seconds, 1) ^ 2
				local back = math.clamp((time - seconds - hold) / lift, 0, 1)
				local dir = raised:Lerp(down, swing * (1 - 0.35 * back)).Unit
				local paw = shoulder + dir * reach
				span(arm, shoulder, paw, 1.3 * s)
				local grip = CFrame.lookAt(paw, paw + dir)
				fist.CFrame = grip
				for k, twig in knuckles do
					local roll = (k - 2) * 0.45
					twig.CFrame = grip * CFrame.Angles(0, roll, 0) * CFrame.new(0, 0, -0.9 * s)
				end
				local fade = back
				arm.Transparency, fist.Transparency = fade, fade
				for _, twig in knuckles do
					twig.Transparency = fade
				end
			end)
			task.delay(seconds, function()
				trail.Enabled = false
			end)
			local pieces = { arm, fist }
			for _, twig in knuckles do
				table.insert(pieces, twig)
			end
			retire(pieces, total + 0.05, false)
		end,
		Impact = function(ctx)
			local s = hit(ctx)
			VfxKit.sound(ctx.root, "SfxEmberBlast", ctx.to, 0.5)
			VfxKit.sound(ctx.root, "SfxFrostShatter", ctx.to, 0.55)
			VfxKit.flash(ctx.root, ctx.to, lit(ctx, 0.4), 1.6 * s, 0.3, ctx.reduce)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.25), ctx.color, 1, 9 * s, 0.4)
			task.delay(0.06, function()
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), DUST, 1, 7 * s, 0.5)
			end)
			debris(ctx, ctx.to, 12, "Shard", 0.9 * s, { HEARTWOOD, BARK }, 6 * s, Enum.Material.Wood)
			debris(ctx, ctx.to, 8, "Petal", 0.9 * s, { ctx.color, LEAF }, 6.5 * s)
			thicket(ctx, ctx.ground, 7, 2.4 * s, DAIS_TOP - 0.3, 0.7, true)
			haze(burst(ctx, CFrame.new(ctx.ground + UP * 0.4), DUST, {
				count = ctx.count(16),
				speed = NumberRange.new(6, 12),
				size = 1.8,
				life = 1.3,
				texture = T.Smoke,
				glow = 0,
				spread = 85,
				drag = 3,
			}))
			pool(ctx, ctx.ground, DAIS_TOP, 2.2, { lit(ctx, 0.3), MOSS, BARK }, 0.3)
			cracks(ctx, ctx.ground, 6, DAIS_TOP - 0.1, 2, lit(ctx, 0.2))
			afterglow(ctx, ctx.to, ctx.color, 16, 2.5, 1.2, true)
			VfxKit.shake(0.5, 0.45, ctx.reduce)
		end,
	},
}

-- Verdant: Rebirth. A bud of light forms in the hand and drifts high over to the fallen ally; it sinks into their dais
-- and roots of light race out over it, a great lotus rises round them and opens, and they stand back up in a column of
-- ivory light while leaves spiral up and flowers ring the dais.
looks.Rebirth = {
	school = "Verdant",
	life = 3.4,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 6)
			local seed = VfxKit.part(ctx.root, lit(ctx, 0.8), Vector3.one * 0.2, CFrame.new(at), Enum.PartType.Ball)
			VfxKit.tween(seed, draw, { Size = Vector3.one * 0.8 * ctx.scale }, Enum.EasingStyle.Quad)
			local bud = petals(ctx, CFrame.new(at), 5, 0.1, ctx.color, 0)
			VfxKit.animate(ctx.root, draw + 0.1, function(alpha)
				local k = 0.1 + 0.45 * ctx.scale * alpha
				local turn = if ctx.reduce then 0 else alpha * 6
				for _, petal in bud do
					petal.Size = PETAL * k
				end
				hingePetals(bud, CFrame.new(at - UP * 0.2 * ctx.scale) * CFrame.Angles(0, turn, 0), k, math.rad(72))
			end)
			VfxKit.ring(ctx.root, facing(ctx, at), lit(ctx, 0.7), 0.8 * ctx.scale, 2.4 * ctx.scale, draw + 0.2)
			LookKit.light(seed, POLLEN, 10, 1.5)
			local pieces = { seed }
			for _, petal in bud do
				table.insert(pieces, petal)
			end
			retire(pieces, draw + 0.15, false)
		end,
		Projectile = function(ctx)
			local seconds = ctx.cue.duration
			local seed = VfxKit.part(
				ctx.root,
				lit(ctx, 0.8),
				Vector3.one * 0.8 * ctx.scale,
				CFrame.new(ctx.from),
				Enum.PartType.Ball
			)
			VfxKit.trail(seed, ctx.glow, 0.8 * ctx.scale, 0.45, ctx.color)
			LookKit.light(seed, POLLEN, 10 * ctx.scale, 2)
			local bud = petals(ctx, CFrame.new(ctx.from), 5, 0.55 * ctx.scale, ctx.color, 0)
			local halo = VfxKit.mesh(
				ctx.root,
				"Ring",
				1.5 * ctx.scale / (VfxKit.MeshSizes.Ring.X / 2),
				lit(ctx, 0.7),
				CFrame.new(ctx.from)
			)
			halo.Transparency = 0.3
			local drift = stream(ctx, seed, POLLEN, 30, {
				count = 0,
				speed = NumberRange.new(0.3, 1),
				size = 0.2,
				life = 0.9,
				drag = 2,
				fade = ctx.glow,
			})
			fly(ctx, 3.5 * ctx.stage, function(frame, alpha)
				seed.CFrame = frame
				local turn = if ctx.reduce then 0 else alpha * 10
				hingePetals(
					bud,
					CFrame.new(frame.Position - UP * 0.35 * ctx.scale) * CFrame.Angles(0, turn, 0),
					0.55 * ctx.scale,
					math.rad(72)
				)
				halo.CFrame = facing(ctx, frame.Position)
			end)
			task.delay(seconds, function()
				drift.Enabled = false
				seed.Transparency = 1
				halo.Transparency = 1
				for _, petal in bud do
					petal.Transparency = 1
				end
			end)
		end,
		Status = function(ctx)
			local s = ctx.scale
			local body = stature(ctx)
			local seconds = ctx.cue.duration
			local center = CFrame.new(ctx.ground + UP * 0.15)
			-- The seed sinks in and roots of light race out over the dais.
			cracks(ctx, ctx.ground, 8, DAIS_TOP - 0.1, seconds, lit(ctx, 0.5))
			VfxKit.flash(ctx.root, ctx.ground + UP * 0.5, lit(ctx, 0.6), 2 * s, 0.3, ctx.reduce)
			-- A great lotus rises round them and opens.
			local size = body * 1.9 / PETAL.Z
			local outer = petals(ctx, center, 8, size, ctx.color, 0)
			local inner = petals(ctx, center, 6, size * 0.75, BLOSSOM, math.pi / 6)
			local opens = if ctx.reduce then 0.25 else 0.5
			VfxKit.animate(ctx.root, seconds, function(alpha)
				local time = alpha * seconds
				local rise = 1 - (1 - math.min(time / (opens * 0.8), 1)) ^ 3
				local open = 1 - (1 - math.clamp((time - opens) / 0.3, 0, 1)) ^ 3
				local fade = math.clamp((time - seconds * 0.65) / (seconds * 0.35), 0, 1)
				local k = 0.25 + 0.75 * rise
				for _, petal in outer do
					petal.Size = PETAL * size * k
					petal.Transparency = 0.1 + 0.9 * fade
				end
				for _, petal in inner do
					petal.Size = PETAL * size * 0.75 * k
					petal.Transparency = 0.2 + 0.8 * fade
				end
				hingePetals(outer, center, size * k, math.rad(84 - 64 * open))
				hingePetals(inner, center, size * 0.75 * k, math.rad(88 - 50 * open))
			end)
			local lotus = table.clone(outer)
			for _, petal in inner do
				table.insert(lotus, petal)
			end
			retire(lotus, seconds + 0.05, false)
			-- They stand back up in a column of light; leaves spiral up and flowers ring the dais.
			task.delay(opens, function()
				local h = body * 3.5
				local column = VfxKit.part(
					ctx.root,
					POLLEN:Lerp(ctx.glow, 0.4),
					Vector3.new(0.5, 1.3 * s, 1.3 * s),
					center * FLAT,
					Enum.PartType.Cylinder
				)
				column.Transparency = 0.7
				VfxKit.tween(column, 0.3, {
					Size = Vector3.new(h, 1.3 * s, 1.3 * s),
					CFrame = center * CFrame.new(0, h / 2, 0) * FLAT,
				}, Enum.EasingStyle.Quart)
				task.delay(0.35, function()
					VfxKit.tween(column, 0.5, { Transparency = 1, Size = Vector3.new(h, 0.6 * s, 0.6 * s) })
				end)
				retire({ column }, 0.9, false)
				VfxKit.flash(ctx.root, ctx.to, lit(ctx, 0.7), 1.6 * s, 0.3, ctx.reduce)
				VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), lit(ctx, 0.5), 1, 5 * s, 0.5)
				VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 0.75)
				spiral(ctx, ctx.ground, body * 2.4, 1.6 * ctx.stage, 4, 0.9)
				pollen(ctx, ctx.to, 26, 90)
				burst(ctx, CFrame.new(ctx.to), BLOSSOM, {
					count = ctx.count(14),
					speed = NumberRange.new(3, 6),
					size = 0.35,
					life = 1.5,
					drag = 2,
					accel = -UP * 1.5,
					spin = 160,
					fade = ctx.glow,
				})
				local turn = math.random() * math.pi * 2
				for i = 1, 6 do
					local angle = turn + i * math.pi / 3
					local spot = ctx.ground
						+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * (DAIS_TOP - 0.45)
						+ UP * 0.15
					flower(ctx, CFrame.new(spot), 4, 0.5 * s, if i % 2 == 0 then BLOSSOM else POLLEN, i * 0.03, 1.4)
				end
			end)
			afterglow(ctx, ctx.to, POLLEN:Lerp(ctx.glow, 0.5), 18, 3, seconds + 0.6, true)
		end,
	},
}

-- Verdant: Purify. A dewdrop gathers in the hand and arcs to the ally; it splashes over their dais, clear water
-- washes up them and the soot and murk lift off and turn to light (the cleanse); then dew rains softly down on them
-- and shoots spring up round the dais (the heal).
looks.Purify = {
	school = "Verdant",
	life = 2.2,
	beats = {
		Rune = function(ctx)
			local at, draw = cast(ctx, 3)
			local drop = VfxKit.part(ctx.root, DEW, Vector3.one * 0.2, CFrame.new(at), Enum.PartType.Ball)
			drop.Transparency = 0.25
			VfxKit.tween(drop, draw, { Size = Vector3.one * 0.7 * ctx.scale }, Enum.EasingStyle.Quad)
			LookKit.light(drop, DEW, 8, 1.2)
			retire({ drop }, draw + 0.05, false)
		end,
		Projectile = function(ctx)
			local seconds = ctx.cue.duration
			local drop =
				VfxKit.part(ctx.root, DEW, Vector3.one * 0.65 * ctx.scale, CFrame.new(ctx.from), Enum.PartType.Ball)
			drop.Transparency = 0.2
			VfxKit.trail(drop, DEW, 0.5 * ctx.scale, 0.3, ctx.color)
			LookKit.light(drop, DEW, 8 * ctx.scale, 1.4)
			local leaves = {
				leaf(ctx, 0.7 * ctx.scale, ctx.color, CFrame.new(ctx.from)),
				leaf(ctx, 0.7 * ctx.scale, lit(ctx, 0.4), CFrame.new(ctx.from)),
			}
			fly(ctx, 1.5 * ctx.stage, function(frame, alpha)
				drop.CFrame = frame
				local spin = if ctx.reduce then 0 else alpha * 12
				for k, piece in leaves do
					local angle = spin + k * math.pi
					local p = frame * (Vector3.new(math.cos(angle), math.sin(angle), 0) * 0.8 * ctx.scale)
					piece.CFrame = CFrame.lookAt(p, p + frame.LookVector)
				end
			end)
			task.delay(seconds, function()
				drop.Transparency = 1
				for _, piece in leaves do
					piece.Transparency = 1
				end
			end)
		end,
		Status = function(ctx)
			local s = ctx.scale
			local body = stature(ctx)
			VfxKit.sound(ctx.root, "SfxBloom", ctx.to, 1.35)
			-- The drop splashes over the dais.
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), DEW, 0.8, 4.5 * s, 0.45)
			burst(ctx, CFrame.new(ctx.ground + UP * 0.3), DEW, {
				count = ctx.count(18),
				speed = NumberRange.new(5, 9),
				size = 0.25,
				life = 0.8,
				spread = 30,
				accel = -UP * 14,
				drag = 0.5,
			})
			-- Clear water washes up them and the blight lifts off, turning to light.
			climb(ctx, ctx.ground + UP * 0.2, DEW, 2 * s, body * 1.5, 0.6)
			task.delay(0.15, function()
				climb(ctx, ctx.ground + UP * 0.2, lit(ctx, 0.5), 1.6 * s, body * 1.5, 0.6)
			end)
			haze(burst(ctx, CFrame.new(ctx.to), BLIGHT, {
				count = ctx.count(16),
				speed = NumberRange.new(2, 5),
				size = 1.3,
				life = 1.2,
				texture = T.Smoke,
				glow = 0,
				fade = ctx.glow,
				accel = UP * 5,
				drag = 1,
			}))
			burst(ctx, CFrame.new(ctx.to), ctx.glow, {
				count = ctx.count(16),
				speed = NumberRange.new(2, 5),
				size = 0.25,
				life = 1.2,
				accel = UP * 3,
				drag = 1.5,
				fade = DEW,
			})
			pool(ctx, ctx.ground, DAIS_TOP * 0.9, 1.2, { DEW, ctx.color, ctx.glow }, 0.4)
			afterglow(ctx, ctx.to, DEW, 10, 1.6, 0.9, true)
		end,
		Heal = function(ctx)
			local s = ctx.scale
			local body = stature(ctx)
			local above = ctx.to + UP * (body * 0.5 + 1.5 * ctx.stage)
			local holder = VfxKit.part(ctx.root, DEW, Vector3.new(2.6 * s, 0.2, 2.6 * s), CFrame.new(above))
			holder.Transparency = 1
			local rain = stream(ctx, holder, DEW, 60, {
				count = 0,
				speed = NumberRange.new(7, 9),
				size = 0.22,
				life = 0.6,
				spread = 8,
			})
			rain.EmissionDirection = Enum.NormalId.Bottom
			-- Drawn out into upright streaks that keep their size down to the dais (seen in Studio: tumbling and
			-- shrinking, they read as dashes in the air).
			rain.Squash = NumberSequence.new(1.4)
			rain.Rotation = NumberRange.new(0)
			rain.RotSpeed = NumberRange.new(0)
			rain.Size = NumberSequence.new(0.22 * ctx.scale)
			task.delay(0.6, function()
				rain.Enabled = false
			end)
			retire({ holder }, 1.2, false)
			blades(ctx, ctx.ground, 6, DAIS_TOP - 0.3, 0.8 * s, 0.6)
			VfxKit.ring(ctx.root, CFrame.new(ctx.ground + UP * 0.2), ctx.color, 1, 4 * s, 0.5)
			pollen(ctx, ctx.ground + UP * 0.4, 10)
			afterglow(ctx, ctx.to, ctx.color, 10, 1.4, 1, true)
		end,
	},
}

return table.freeze(looks)
