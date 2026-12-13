--!strict
-- P10l: the quest navigation arrow's look. Owner: A. A golden arrowhead that floats a little above the ground in
-- front of the player, with a soft glow under it, a few sparks, and the distance beneath it. QuestNavigation moves
-- and aims it; this only builds and paints it.
--
-- The art is the AssetRegistry "QuestArrow" template (a Model pointing along -Z, pivoted at its center; parts named
-- Glow* are the glowing inlay). Until that exists in the place, a stand-in is built from parts here: two wedges for
-- the head, a shaft and a gem, with a neon inlay.

local ArenaView = require("./ArenaView")
local VfxKit = require("./VfxKit")

local QuestArrow = {}

QuestArrow.Gold = Color3.fromRGB(227, 179, 65) -- Palette.Gold
QuestArrow.GoldReady = Color3.fromRGB(255, 214, 120) -- ready to hand in: a little brighter
QuestArrow.GlowColor = Color3.fromRGB(255, 200, 90)
QuestArrow.Length = 2.6 -- studs, tip to tail; the template is scaled to this

export type Arrow = {
	model: Model,
	body: { BasePart }, -- the gold parts
	glow: { BasePart }, -- the neon inlay
	base: { [BasePart]: CFrame }, -- each part's offset from the pivot, at scale 1
	sizes: { [BasePart]: Vector3 },
	disc: Part, -- the glow on the ground
	light: PointLight,
	sparks: ParticleEmitter,
	label: BillboardGui,
	distance: TextLabel,
	note: TextLabel, -- "No clear path" and the like
	marker: TextLabel, -- ready to hand in
	shown: number, -- 0..1, faded in and out
	pulse: number?, -- os.clock() a completion pulse started
}

local function part(class: string, props: { [string]: any }): BasePart
	local p = Instance.new(class) :: BasePart
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

-- The stand-in: a flat arrowhead (two wedges), a short shaft and a diamond gem at the tail, each with a neon inlay.
local function standIn(): Model
	local model = Instance.new("Model")
	model.Name = "QuestArrow"
	local W, L, T = 2.0, 1.6, 0.34 -- head width, head length, thickness
	local function head(name: string, scale: number, y: number, material: Enum.Material)
		for _, side in { 1, -1 } do
			part("WedgePart", {
				Name = name,
				Size = Vector3.new(T * scale, W / 2 * scale, L * scale),
				Material = material,
				CFrame = CFrame.new(side * W / 4 * scale, y, -L / 2 * scale - 0.2)
					* CFrame.Angles(0, 0, -side * math.pi / 2),
				Parent = model,
			})
		end
	end
	head("Head", 1, 0, Enum.Material.Metal)
	head("GlowHead", 0.55, T / 2, Enum.Material.Neon)
	part("Part", {
		Name = "Shaft",
		Size = Vector3.new(0.5, T * 0.8, 1.0),
		Material = Enum.Material.Metal,
		CFrame = CFrame.new(0, 0, 0.3),
		Parent = model,
	})
	part("Part", {
		Name = "GlowShaft",
		Size = Vector3.new(0.18, 0.06, 0.8),
		Material = Enum.Material.Neon,
		CFrame = CFrame.new(0, T * 0.42, 0.3),
		Parent = model,
	})
	part("Part", {
		Name = "Gem",
		Size = Vector3.new(0.62, T, 0.62),
		Material = Enum.Material.Metal,
		CFrame = CFrame.new(0, 0, 0.95) * CFrame.Angles(0, math.pi / 4, 0),
		Parent = model,
	})
	part("Part", {
		Name = "GlowGem",
		Size = Vector3.new(0.3, 0.06, 0.3),
		Material = Enum.Material.Neon,
		CFrame = CFrame.new(0, T / 2 + 0.02, 0.95) * CFrame.Angles(0, math.pi / 4, 0),
		Parent = model,
	})
	model.WorldPivot = CFrame.new()
	return model
end

function QuestArrow.new(parent: Instance): Arrow
	local template = ArenaView.findAsset("QuestArrow")
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
		local size = model:GetExtentsSize()
		model:ScaleTo(model:GetScale() * QuestArrow.Length / math.max(size.X, size.Z, 0.01))
	else
		model = standIn()
	end
	model.Name = "QuestArrow"
	local body, glow, base, sizes = {}, {}, {}, {}
	local pivot = model:GetPivot()
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			if string.sub(d.Name, 1, 4) == "Glow" then
				d.Material = Enum.Material.Neon
				table.insert(glow, d)
			else
				table.insert(body, d)
			end
			base[d] = pivot:ToObjectSpace(d.CFrame)
			sizes[d] = d.Size
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local anchor = (body[1] or glow[1]) :: BasePart
	local disc = part("Part", {
		Name = "GroundGlow",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, 3.2, 3.2),
		Material = Enum.Material.Neon,
		Color = QuestArrow.GlowColor,
		Transparency = 0.85,
		Parent = model,
	}) :: Part
	local light = Instance.new("PointLight")
	light.Color = QuestArrow.GlowColor
	light.Range = 9
	light.Brightness = 0.9
	light.Shadows = false
	light.Parent = anchor
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = VfxKit.Textures.Spark
	sparks.Color = ColorSequence.new(QuestArrow.GlowColor)
	sparks.LightEmission = 1
	sparks.Rate = 5
	sparks.Lifetime = NumberRange.new(0.6, 1.0)
	sparks.Speed = NumberRange.new(0.2, 0.6)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	sparks.LockedToPart = false
	sparks.Parent = anchor

	local label = Instance.new("BillboardGui")
	label.Name = "Distance"
	label.Adornee = anchor
	label.Size = UDim2.fromOffset(150, 44)
	label.StudsOffsetWorldSpace = Vector3.new(0, -1.15, 0)
	label.AlwaysOnTop = true
	label.LightInfluence = 0
	label.MaxDistance = 80
	label.ResetOnSpawn = false
	label.Parent = model
	local function line(name: string, y: number, h: number, size: number, color: Color3): TextLabel
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(0, y)
		t.Size = UDim2.new(1, 0, 0, h)
		t.Font = Enum.Font.GothamBold
		t.TextSize = size
		t.TextColor3 = color
		t.TextStrokeColor3 = Color3.fromRGB(30, 22, 10)
		t.TextStrokeTransparency = 0.35
		t.Text = ""
		t.Parent = label
		return t
	end
	local distance = line("Distance", 0, 22, 17, Color3.fromRGB(255, 236, 190))
	local note = line("Note", 22, 18, 13, Color3.fromRGB(235, 220, 200))
	local marker = line("Marker", -20, 20, 16, QuestArrow.GoldReady)
	marker.Text = "✓ Ready to turn in" -- ✓ draws on iPhones (seen in the battle HUD); other symbols may not

	model.Parent = parent
	return {
		model = model,
		body = body,
		glow = glow,
		base = base,
		sizes = sizes,
		disc = disc,
		light = light,
		sparks = sparks,
		label = label,
		distance = distance,
		note = note,
		marker = marker,
		shown = 0,
		pulse = nil,
	}
end

export type Look = {
	visible: boolean,
	pivot: CFrame, -- where the arrow floats and which way it points (-Z)
	ground: Vector3?, -- the floor under it (for the glow disc)
	glow: number, -- 0..1 (QuestNav.glow)
	ready: boolean,
	text: string,
	note: string,
	reduce: boolean, -- reduce motion: no sparks, no pulse growth
}

QuestArrow.PulseSeconds = 0.55
QuestArrow.FadeRate = 8 -- per second

-- A short burst of light and growth as the arrow reaches its objective; it then fades out (QuestNavigation hides it).
function QuestArrow.pulse(a: Arrow, now: number)
	a.pulse = now
end

-- Paints the arrow for this frame.
function QuestArrow.render(a: Arrow, look: Look, now: number, dt: number)
	local pulseT = if a.pulse then (now - a.pulse) / QuestArrow.PulseSeconds else nil
	if pulseT and pulseT >= 1 then
		a.pulse, pulseT = nil, nil
	end
	local want = if look.visible then 1 else 0
	if pulseT then
		want = 1 - pulseT -- the pulse fades the arrow out itself
	end
	local step = math.min(1, dt * QuestArrow.FadeRate)
	a.shown += (want - a.shown) * step
	if pulseT == nil and not look.visible and a.shown < 0.02 then
		a.shown = 0
	end
	local shown = a.shown
	local hidden = shown <= 0.001
	local scale = if pulseT and not look.reduce then 1 + 0.6 * math.sin(pulseT * math.pi / 2) else 1
	local gold = if look.ready then QuestArrow.GoldReady else QuestArrow.Gold
	local glowAmount = if pulseT then 1 else look.glow
	local pivot = look.pivot
	for p, offset in a.base do
		local o = offset.Position * scale
		p.CFrame = pivot * CFrame.new(o) * offset.Rotation
		p.Size = a.sizes[p] * scale
	end
	for _, p in a.body do
		p.Color = gold
		p.Transparency = if hidden then 1 else 1 - shown
	end
	for _, p in a.glow do
		p.Color = QuestArrow.GlowColor:Lerp(Color3.new(1, 1, 1), if look.ready then 0.25 else 0)
		p.Transparency = if hidden then 1 else 1 - shown * (0.35 + 0.65 * glowAmount)
	end
	local ground = look.ground or (pivot.Position - Vector3.new(0, 1.4, 0))
	a.disc.CFrame = CFrame.new(ground + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	a.disc.Size = Vector3.new(0.06, 3.2 * scale, 3.2 * scale)
	a.disc.Transparency = if hidden then 1 else 1 - shown * 0.22 * glowAmount
	a.light.Brightness = shown * (0.35 + 0.75 * glowAmount) * (if look.ready then 1.25 else 1)
	a.light.Enabled = not hidden
	a.sparks.Enabled = not hidden and not look.reduce and look.visible
	a.sparks.Rate = 3 + 4 * glowAmount
	a.label.Enabled = not hidden and look.visible
	a.distance.Text = look.text
	a.note.Text = look.note
	a.marker.Visible = look.ready
end

function QuestArrow.destroy(a: Arrow)
	a.model:Destroy()
end

return table.freeze(QuestArrow)
