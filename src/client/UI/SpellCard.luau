--!strict
-- P8f: the spell card. Owner: U. One portrait template for every spell and school, used by the battle hand (and next
-- the deck editor, spellbook and unlock rewards): name and cost badge on top, a framed art window (about 46% of the
-- card), a school and targets strip, an effect panel of icon + number rows, team-ups along the bottom. Everything on
-- it comes from the spell's data (SpellDetails.rows, SpellDetails.teamUps) and its school's dress (CardTheme); the art
-- from CardArt, else a drawn placeholder. Two faces:
--   Standard: the full card. Below a size where the effect words would be too small to read, its rows show icon and
--   number only, two to a line (the hand's resting cards on desktop); grown, they show their words.
--   Compact: phones' small near-square hand cards: name, cost, art, target mark and the first number.
-- SpellCard.newDetails/drawDetails is the inspection panel: every rule, number and team-up in words.

local TextService = game:GetService("TextService")

local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SpellDetails = require("@game/ReplicatedStorage/Shared/Spells/SpellDetails")
local SpellSpeed = require("@game/ReplicatedStorage/Shared/Spells/SpellSpeed")
local CardTheme = require("@game/ReplicatedStorage/Shared/Art/CardTheme")
local CardArt = require("@game/ReplicatedStorage/Shared/Art/CardArt")
local StatusIcons = require("@game/ReplicatedStorage/Shared/Art/StatusIcons")

type Spell = SpellConfig.Spell

export type Mode = "Standard" | "Compact"

export type State = {
	affordable: boolean, -- false: the cost badge turns grey with a red ring, and the card dims
	dimmed: boolean?, -- true: dims without the red ring (cards locked while waiting)
	selected: boolean?, -- school glow round the card
	cost: number?, -- the cost to show (the hand's own cost), else the spell's
	-- P10p: a reaction this card would set off now (Ready: a gold ring and tag) or could if a teammate's spell lands
	-- first (Potential: a softer ring); `names` for the tag.
	reaction: { status: string, names: string }?,
}

type RowUi = {
	frame: Frame,
	icon: ImageLabel,
	mark: Frame,
	markText: TextLabel,
	value: TextLabel,
	label: TextLabel,
}

export type Card = {
	button: TextButton,
	glow: Frame,
	glowStroke: UIStroke,
	body: Frame,
	bodyGradient: UIGradient,
	trim: UIStroke,
	trimGradient: UIGradient,
	inner: Frame,
	innerStroke: UIStroke,
	brackets: { Frame },
	ornaments: Frame,
	emblem: Frame,
	emblemIcon: ImageLabel,
	name: TextLabel,
	nameSize: UITextSizeConstraint,
	badge: Frame,
	badgeGradient: UIGradient,
	badgeStroke: UIStroke,
	badgeText: TextLabel,
	art: Frame,
	artGradient: UIGradient,
	artStroke: UIStroke,
	halos: { Frame },
	motif: ImageLabel,
	picture: ImageLabel,
	strip: Frame,
	marks: Frame,
	stripText: TextLabel,
	panel: Frame,
	rows: { RowUi },
	footer: TextLabel,
	shade: Frame,
	reactionRing: Frame, -- P10p
	reactionStroke: UIStroke,
	reactionTag: TextLabel,
	key: string?, -- what was last laid out (spell, mode, size)
	ornamentKind: string?,
}

local SpellCard = {}

SpellCard.TitleFont = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
SpellCard.NumberFont = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
SpellCard.LabelFont = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.SemiBold)
SpellCard.BodyFont = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium)
SpellCard.MaxRows = 5
-- P8h: target icons stand out of the strip (a tile 1.5x its height beside the words, 2.1x alone, over the art's foot and the panel's top) and
-- are tinted toward the side's color by this much.
SpellCard.TargetIconScale = 1.5
SpellCard.TargetIconAlone = 2.1 -- small cards: no strip words, so the icon alone in the middle can be bigger
SpellCard.TargetIconCompact = 0.95
SpellCard.TargetTint = 0.6
SpellCard.MinLabelText = 10 -- px: below this the rows drop their words (icon and number only)
SpellCard.MeasureMargin = 1.15 -- Montserrat runs about this much wider than Gotham, which measures it
SpellCard.MinWordSize = 8 -- px: a row's words that only fit this small are left off (the inspection has them)
SpellCard.MinStripText = 9 -- px: below this the strip shows its marks only

local CREAM = Color3.fromHex("#F7EED8")
local PARCHMENT = Color3.fromHex("#EFE5CE")
local INK = Color3.fromHex("#22263A")
local SOFT_INK = Color3.fromHex("#5A5F78")
local BLACK = Color3.new(0, 0, 0)
local GOLD = Color3.fromHex("#E3B341") -- Palette.Gold (P10p: a reaction ready)

local hexCache: { [string]: Color3 } = {}
local function hex(value: string): Color3
	local c = hexCache[value]
	if not c then
		c = Color3.fromHex(value)
		hexCache[value] = c
	end
	return c
end

local function make(className: string, props: { [string]: any }): any
	local instance = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	instance.Parent = props.Parent
	return instance
end

local function frame(parent: Instance, z: number, props: { [string]: any }?): Frame
	local f = make("Frame", { Parent = parent, BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = z })
	for key, value in props or {} do
		(f :: any)[key] = value
	end
	return f
end

local function corner(parent: Instance, scale: number, offset: number?): UICorner
	return make("UICorner", { Parent = parent, CornerRadius = UDim.new(scale, offset or 0) })
end

local function text(parent: Instance, z: number, font: Font, color: Color3): TextLabel
	return make("TextLabel", {
		Parent = parent,
		BackgroundTransparency = 1,
		FontFace = font,
		TextColor3 = color,
		Text = "",
		ZIndex = z,
		TextWrapped = false,
	})
end

local function metalSequence(theme: CardTheme.Theme): ColorSequence
	local metal, dark = hex(theme.metal), hex(theme.metalDark)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, metal),
		ColorSequenceKeypoint.new(0.45, metal:Lerp(Color3.new(1, 1, 1), 0.35)),
		ColorSequenceKeypoint.new(0.55, metal),
		ColorSequenceKeypoint.new(1, dark),
	})
end

local function iconInto(image: ImageLabel, kind: string?): boolean
	local icon = if kind then StatusIcons.get(kind) else nil
	image.Visible = icon ~= nil
	if icon then
		image.Image = icon.image
		image.ImageRectOffset = Vector2.new(icon.x, icon.y)
		image.ImageRectSize = Vector2.new(icon.size, icon.size)
	end
	return icon ~= nil
end

local function place(g: GuiObject, x: number, y: number, w: number, h: number)
	g.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
	g.Size = UDim2.fromOffset(math.max(0, math.floor(w + 0.5)), math.max(0, math.floor(h + 0.5)))
end

-- Ornament shapes, in a box's 0..1 space.
local function shape(parent: Instance, x: number, y: number, w: number, h: number, rot: number, round: number?): Frame
	local f = frame(parent, 6, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		Rotation = rot,
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
	})
	if round then
		corner(f, round)
	end
	return f
end

local function ring(parent: Instance, x: number, y: number, size: number, thickness: number): Frame
	local f = shape(parent, x, y, size, size, 0, 0.5)
	f.BackgroundTransparency = 1
	make("UIStroke", { Parent = f, Thickness = thickness, Color = Color3.new(1, 1, 1) })
	return f
end

-- One corner ornament per school (CardTheme.Ornament), drawn white and tinted by the caller's gradient.
local ORNAMENTS: { [string]: (Frame) -> () } = {
	Flame = function(box)
		shape(box, 0.5, 0.55, 0.26, 0.85, 0, 1)
		shape(box, 0.28, 0.66, 0.2, 0.56, -24, 1)
		shape(box, 0.72, 0.66, 0.2, 0.56, 24, 1)
	end,
	Crystal = function(box)
		shape(box, 0.5, 0.5, 0.16, 0.9, 0)
		shape(box, 0.3, 0.62, 0.13, 0.6, -22)
		shape(box, 0.7, 0.62, 0.13, 0.6, 22)
	end,
	Bolt = function(box)
		shape(box, 0.42, 0.24, 0.12, 0.46, 28)
		shape(box, 0.52, 0.5, 0.12, 0.42, -40)
		shape(box, 0.6, 0.76, 0.12, 0.46, 28)
	end,
	Leaf = function(box)
		shape(box, 0.34, 0.48, 0.3, 0.7, -38, 1)
		shape(box, 0.66, 0.48, 0.3, 0.7, 38, 1)
		shape(box, 0.5, 0.82, 0.07, 0.36, 0)
	end,
	Wind = function(box)
		local clip = frame(box, 6, { Size = UDim2.fromScale(1, 0.55), ClipsDescendants = true })
		ring(clip, 0.5, 0.95, 0.9, 2)
		ring(clip, 0.5, 1.05, 0.6, 2)
		shape(box, 0.5, 0.72, 0.5, 0.08, 0, 1)
	end,
	Rune = function(box)
		local d = shape(box, 0.5, 0.5, 0.5, 0.5, 45)
		d.BackgroundTransparency = 1
		make("UIStroke", { Parent = d, Thickness = 2, Color = Color3.new(1, 1, 1) })
		shape(box, 0.5, 0.5, 0.16, 0.16, 0, 0.5)
	end,
}

local function drawOrnaments(card: Card, theme: CardTheme.Theme)
	if card.ornamentKind == theme.ornament then
		return
	end
	card.ornamentKind = theme.ornament
	card.ornaments:ClearAllChildren()
	local draw = ORNAMENTS[theme.ornament] or ORNAMENTS.Rune
	-- Bottom corners and a crest over the art window; sized and placed by layout().
	for _, name in { "BottomLeft", "BottomRight", "Crest" } do
		local box = frame(card.ornaments, 6, { Name = name })
		draw(box)
		for _, child in box:GetDescendants() do
			if child:IsA("Frame") and child.BackgroundTransparency < 1 then
				make("UIGradient", { Parent = child, Color = metalSequence(theme), Rotation = 90 })
			elseif child:IsA("UIStroke") then
				child.Color = hex(theme.metal)
			end
		end
	end
end

local function makeRow(parent: Instance): RowUi
	local f = frame(parent, 5)
	local icon = make("ImageLabel", {
		Parent = f,
		BackgroundTransparency = 1,
		ZIndex = 6,
		ScaleType = Enum.ScaleType.Fit,
	})
	-- No sheet icon (yet) for this effect: a small school-colored disc with a letter, or the energy coin.
	local mark = frame(f, 6, { BackgroundTransparency = 0 })
	corner(mark, 0.5)
	local markText = text(mark, 7, SpellCard.NumberFont, INK)
	markText.Size = UDim2.fromScale(1, 1)
	markText.TextScaled = true
	local value = text(f, 6, SpellCard.NumberFont, INK)
	value.TextXAlignment = Enum.TextXAlignment.Left
	local label = text(f, 6, SpellCard.LabelFont, SOFT_INK)
	label.TextXAlignment = Enum.TextXAlignment.Right
	return {
		frame = f,
		icon = icon,
		mark = mark,
		markText = markText,
		value = value,
		label = label,
	}
end

function SpellCard.new(parent: Instance, name: string?): Card
	local button: TextButton = make("TextButton", {
		Parent = parent,
		Name = name or "SpellCard",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Selectable = true,
	})
	local glow = frame(button, 0, { BackgroundTransparency = 0.55, Visible = false })
	corner(glow, 0.09)
	local glowStroke = make("UIStroke", { Parent = glow, Thickness = 3, Transparency = 0.1 })
	local body = frame(
		button,
		1,
		{ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1) }
	)
	corner(body, 0.07)
	local bodyGradient = make("UIGradient", { Parent = body, Rotation = 90 })
	local trim = make("UIStroke", { Parent = body, Thickness = 2, Color = Color3.new(1, 1, 1) })
	local trimGradient = make("UIGradient", { Parent = trim, Rotation = 45 })
	local inner = frame(button, 2)
	corner(inner, 0.06)
	local innerStroke = make("UIStroke", { Parent = inner, Thickness = 1, Transparency = 0.35 })
	local brackets = {}
	for _ = 1, 8 do
		table.insert(brackets, frame(button, 3, { BackgroundTransparency = 0 }))
	end
	local ornaments = frame(button, 6, { Size = UDim2.fromScale(1, 1) })

	local emblem = frame(button, 6, { BackgroundTransparency = 0 })
	corner(emblem, 0.5)
	make("UIStroke", { Parent = emblem, Thickness = 1.5, Name = "Trim" })
	local emblemIcon = make("ImageLabel", {
		Parent = emblem,
		BackgroundTransparency = 1,
		ZIndex = 7,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.86, 0.86),
	})

	local name_ = text(button, 6, SpellCard.TitleFont, CREAM)
	name_.TextScaled = true
	name_.TextWrapped = true
	local nameSize = make("UITextSizeConstraint", { Parent = name_, MinTextSize = 8, MaxTextSize = 30 })
	make("UIStroke", {
		Parent = name_,
		Thickness = 1,
		Transparency = 0.55,
		Color = BLACK,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	})

	local badge = frame(button, 8, { BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1) })
	corner(badge, 0.5)
	local badgeGradient = make("UIGradient", { Parent = badge, Rotation = 120 })
	local badgeStroke = make("UIStroke", { Parent = badge, Thickness = 2 })
	local badgeText = text(badge, 9, SpellCard.NumberFont, INK)
	badgeText.Size = UDim2.fromScale(1, 1)
	badgeText.TextScaled = true
	make("UIPadding", {
		Parent = badgeText,
		PaddingTop = UDim.new(0.2, 0),
		PaddingBottom = UDim.new(0.2, 0),
		PaddingLeft = UDim.new(0.2, 0),
		PaddingRight = UDim.new(0.2, 0),
	})

	local art = frame(
		button,
		3,
		{ BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1), ClipsDescendants = true }
	)
	corner(art, 0.05)
	local artGradient = make("UIGradient", { Parent = art, Rotation = 90 })
	local artStroke = make("UIStroke", { Parent = art, Thickness = 1.5 })
	local halos = {}
	for i, size in { 1.05, 0.78, 0.52 } do
		local halo = frame(art, 4, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(size, size),
			BackgroundTransparency = 0.84 - i * 0.06,
		})
		make("UIAspectRatioConstraint", { Parent = halo, AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height })
		corner(halo, 0.5)
		table.insert(halos, halo)
	end
	local motif = make("ImageLabel", {
		Parent = art,
		BackgroundTransparency = 1,
		ZIndex = 5,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		ScaleType = Enum.ScaleType.Fit,
	})
	make("UIAspectRatioConstraint", { Parent = motif, AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height })
	local picture = make("ImageLabel", {
		Parent = art,
		BackgroundTransparency = 1,
		ZIndex = 5,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Crop, -- never stretched
		Visible = false,
	})

	local strip = frame(button, 4, { BackgroundTransparency = 0.1 })
	corner(strip, 0.3)
	local marks = frame(strip, 5)
	local stripText = text(strip, 5, SpellCard.LabelFont, CREAM)

	local panel = frame(button, 4, { BackgroundTransparency = 0, BackgroundColor3 = PARCHMENT })
	corner(panel, 0.1)
	make("UIGradient", {
		Parent = panel,
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("#E2D5B8")),
	})
	local rows = {}
	for _ = 1, SpellCard.MaxRows do
		table.insert(rows, makeRow(panel))
	end
	local footer = text(button, 6, SpellCard.LabelFont, CREAM)
	footer.TextScaled = true
	make("UITextSizeConstraint", { Parent = footer, MinTextSize = 7, MaxTextSize = 16 })

	local shade =
		frame(button, 10, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BackgroundColor3 = BLACK })
	corner(shade, 0.07)

	-- P10p: the reaction ring and its tag along the top edge.
	local reactionRing = frame(button, 0, { Visible = false, Name = "ReactionRing" })
	corner(reactionRing, 0.09)
	local reactionStroke = make("UIStroke", { Parent = reactionRing, Thickness = 3 })
	local reactionTag = text(button, 12, SpellCard.LabelFont, INK)
	reactionTag.Name = "ReactionTag"
	reactionTag.Visible = false
	reactionTag.BackgroundTransparency = 0
	reactionTag.TextScaled = true
	reactionTag.AnchorPoint = Vector2.new(0.5, 0.5)
	corner(reactionTag, 0.5)
	make("UITextSizeConstraint", { Parent = reactionTag, MinTextSize = 7, MaxTextSize = 14 })
	make("UIPadding", { Parent = reactionTag, PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) })
	return {
		button = button,
		glow = glow,
		glowStroke = glowStroke,
		body = body,
		bodyGradient = bodyGradient,
		trim = trim,
		trimGradient = trimGradient,
		inner = inner,
		innerStroke = innerStroke,
		brackets = brackets,
		ornaments = ornaments,
		emblem = emblem,
		emblemIcon = emblemIcon,
		name = name_,
		nameSize = nameSize,
		badge = badge,
		badgeGradient = badgeGradient,
		badgeStroke = badgeStroke,
		badgeText = badgeText,
		art = art,
		artGradient = artGradient,
		artStroke = artStroke,
		halos = halos,
		motif = motif,
		picture = picture,
		strip = strip,
		marks = marks,
		stripText = stripText,
		panel = panel,
		rows = rows,
		footer = footer,
		shade = shade,
		reactionRing = reactionRing,
		reactionStroke = reactionStroke,
		reactionTag = reactionTag,
	}
end

-- Target marks: diamonds for enemies, circles for your side, one or three (CardTheme.Targets).
local function drawMarks(holder: Frame, mark: CardTheme.TargetMark, size: number)
	holder:ClearAllChildren()
	local color = hex(if mark.side == "Enemy" then CardTheme.EnemyMark else CardTheme.AllyMark)
	local icon = StatusIcons.get(mark.icon)
	if icon then -- P8g: one icon from the card sheet says the side and the count
		-- P8h: a rim and a tint in the side's color (red enemies, green your side), so the side reads even
		-- where the tile is small; the glyph's shape still says it without color.
		local rim = math.max(1, math.floor(size * 0.07))
		local plate = frame(holder, 6, {
			Name = "TargetRim",
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 0,
			BackgroundColor3 = color,
		})
		corner(plate, 0.24)
		make("ImageLabel", {
			Parent = plate,
			Name = "TargetIcon",
			ZIndex = 7,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(rim, rim),
			Size = UDim2.fromOffset(size - 2 * rim, size - 2 * rim),
			Image = icon.image,
			ImageColor3 = Color3.new(1, 1, 1):Lerp(color, SpellCard.TargetTint),
			ImageRectOffset = Vector2.new(icon.x, icon.y),
			ImageRectSize = Vector2.new(icon.size, icon.size),
		})
		holder.Size = UDim2.fromOffset(size, size)
		return
	end
	local step = size * 0.62
	for i = 1, mark.count do
		local x = (i - 1) * step + size / 2
		local s = if mark.count > 1 then size * 0.78 else size
		local f = frame(holder, 6, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, size / 2),
			Size = UDim2.fromOffset(
				s * (if mark.shape == "Diamond" then 0.72 else 0.86),
				s * (if mark.shape == "Diamond" then 0.72 else 0.86)
			),
			BackgroundTransparency = if mark.shape == "Hollow" or mark.shape == "Ring" then 1 else 0,
			BackgroundColor3 = color,
			Rotation = if mark.shape == "Diamond" then 45 else 0,
		})
		if mark.shape ~= "Diamond" then
			corner(f, 0.5)
		end
		make("UIStroke", {
			Parent = f,
			Thickness = if mark.shape == "Hollow" or mark.shape == "Ring" then 2 else 1,
			Color = if mark.shape == "Hollow" or mark.shape == "Ring" then color else BLACK,
			Transparency = if mark.shape == "Hollow" or mark.shape == "Ring" then 0 else 0.5,
		})
		if mark.shape == "Ring" then
			local dot = frame(f, 7, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.4, 0.4),
				BackgroundTransparency = 0,
				BackgroundColor3 = color,
			})
			corner(dot, 0.5)
		end
	end
	holder.Size = UDim2.fromOffset(size + (mark.count - 1) * step, size)
end

local function drawRow(
	ui: RowUi,
	data: SpellDetails.Row?,
	theme: CardTheme.Theme,
	x: number,
	y: number,
	w: number,
	h: number,
	words: boolean
)
	ui.frame.Visible = data ~= nil
	if not data then
		return
	end
	place(ui.frame, x, y, w, h)
	local iconSize = math.floor(h * 0.86)
	local hasIcon = iconInto(ui.icon, data.icon)
	place(ui.icon, 0, (h - iconSize) / 2, iconSize, iconSize)
	ui.mark.Visible = not hasIcon
	if not hasIcon then
		local m = math.floor(iconSize * 0.8)
		place(ui.mark, (iconSize - m) / 2, (h - m) / 2, m, m)
		local energy = data.icon == "Energy"
		ui.mark.BackgroundColor3 = if energy then hex("#E3B341") else hex(theme.main)
		ui.markText.Text = if energy then "" else string.sub(data.kind, 1, 1) -- energy: the plain gold coin
	end
	local valueX = iconSize + math.floor(h * 0.18)
	-- Text is measured in Gotham; the card draws Montserrat, a little wider (MeasureMargin).
	local function width(s: string, size: number, font: Enum.Font): number
		return TextService:GetTextSize(s, size, font, Vector2.new(1000, 100)).X * SpellCard.MeasureMargin
	end
	-- As big as the row allows, smaller if the number needs it (a narrow column on a small card).
	local valueSize = math.floor(h * (if words then 0.66 else 0.7))
	local room = w - valueX - (if words then math.floor(w * 0.45) else 0)
	while valueSize > 8 and width(data.value, valueSize, Enum.Font.GothamBold) > room do
		valueSize -= 1
	end
	local label = data.label .. (if data.conditional then "*" else "")
	local fullValue = valueSize
	local function labelRoom(): number
		return w
			- (valueX + width(data.value, valueSize, Enum.Font.GothamBold) + math.floor(h * 0.3))
			- math.floor(h * 0.1)
	end
	if words then
		-- A lone big number gives way first, so the words stay readable.
		local fit = width(label, SpellCard.MinLabelText, Enum.Font.GothamMedium)
		while valueSize > math.floor(h * 0.4) and labelRoom() < fit do
			valueSize -= 1
		end
	end
	ui.value.Text = data.value
	ui.value.TextSize = valueSize
	ui.value.TextColor3 = if data.conditional then hex(theme.metalDark) else INK
	place(ui.value, valueX, 0, w - valueX, h)
	ui.label.Visible = words
	if words then
		-- The words take what the number leaves, on one line, shrinking to fit (never under 8 px: then cut short).
		local labelW = labelRoom()
		local size = math.floor(h * 0.5)
		while size > 8 and width(label, size, Enum.Font.GothamMedium) > labelW do
			size -= 1
		end
		ui.label.Text = label
		ui.label.TextSize = size
		ui.label.Visible = size > SpellCard.MinWordSize -- too small to read: icon and number only
		if not ui.label.Visible then
			ui.value.TextSize = fullValue -- the number keeps its size, then
		end
		ui.label.TextTruncate = Enum.TextTruncate.AtEnd
		place(ui.label, w - labelW - math.floor(h * 0.1), 0, labelW, h)
	end
end

local function layout(card: Card, spell: Spell, w: number, h: number, mode: Mode)
	local theme = CardTheme.get(spell.school)
	local compact = mode == "Compact"
	local pad = math.max(3, math.floor(w * 0.06))
	local metal = hex(theme.metal)

	-- Body, trim, inner line, glow.
	card.bodyGradient.Color = ColorSequence.new(hex(theme.deep), hex(theme.dark))
	card.trim.Thickness = math.clamp(math.floor(w / 70), 2, 4)
	card.trimGradient.Color = metalSequence(theme)
	local inset = math.max(2, math.floor(w * 0.035))
	place(card.inner, inset, inset, w - 2 * inset, h - 2 * inset)
	card.innerStroke.Color = hex(theme.main)
	local g = math.max(4, math.floor(w * 0.04))
	place(card.glow, -g, -g, w + 2 * g, h + 2 * g)
	card.glow.BackgroundColor3 = hex(theme.main)
	card.glowStroke.Color = hex(theme.glow)

	-- Corner brackets (two bars each).
	local len, thick = math.floor(w * 0.16), math.max(2, math.floor(w / 80))
	local b = card.brackets
	local corners = {
		{ inset, inset, 1, 1 },
		{ w - inset, inset, -1, 1 },
		{ inset, h - inset, 1, -1 },
		{ w - inset, h - inset, -1, -1 },
	}
	for i, c in corners do
		local x0, y0, dx, dy = c[1], c[2], c[3], c[4]
		local hBar, vBar = b[i * 2 - 1], b[i * 2]
		place(hBar, if dx > 0 then x0 else x0 - len, if dy > 0 then y0 else y0 - thick, len, thick)
		place(vBar, if dx > 0 then x0 else x0 - thick, if dy > 0 then y0 else y0 - len, thick, len)
		hBar.BackgroundColor3, vBar.BackgroundColor3 = metal, metal
	end

	-- Cost badge, over the top right corner.
	local d = math.floor(if compact then w * 0.28 else math.min(w * 0.24, h * 0.16))
	place(card.badge, w - d * 0.92, -d * 0.1, d, d)
	card.badgeText.Text = tostring(spell.cost)

	-- Name; the emblem where there is room.
	local nameTop = math.floor(h * 0.035)
	local nameH = math.floor(h * (if compact then 0.27 else 0.105))
	local emblemD = math.floor(nameH * 0.8)
	local showEmblem = not compact and w >= 170
	card.emblem.Visible = showEmblem
	local nameX = pad + (if showEmblem then emblemD + math.floor(pad * 0.5) else 0)
	if showEmblem then
		place(card.emblem, pad, nameTop + (nameH - emblemD) / 2, emblemD, emblemD)
		card.emblem.BackgroundColor3 = hex(theme.dark)
		local trim = card.emblem:FindFirstChild("Trim") :: UIStroke
		trim.Color = metal
		iconInto(card.emblemIcon, theme.motif)
	end
	place(card.name, nameX, nameTop, w - d * 0.95 - nameX - math.floor(pad * 0.4), nameH)
	card.name.Text = spell.displayName
	card.name.TextXAlignment = if compact then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	card.nameSize.MaxTextSize = math.floor(nameH * (if compact then 0.5 else 0.72))

	-- Art window.
	local artTop = nameTop + nameH + math.floor(h * 0.012)
	local artH = math.floor(h * (if compact then 0.4 else 0.45))
	place(card.art, pad, artTop, w - 2 * pad, artH)
	card.artStroke.Color = metal
	local art = CardArt.get(spell.id, spell.school)
	card.picture.Visible = art.image ~= nil
	if art.image then
		card.picture.Image = art.image
	end
	local main = hex(theme.main)
	card.artGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, main:Lerp(hex(theme.deep), 0.45)),
		ColorSequenceKeypoint.new(0.6, hex(theme.deep)),
		ColorSequenceKeypoint.new(1, hex(theme.dark)),
	})
	for _, halo in card.halos do
		halo.BackgroundColor3 = hex(theme.glow)
		halo.Visible = art.image == nil
	end
	card.motif.Visible = art.image == nil and iconInto(card.motif, theme.motif)

	-- Ornaments: bottom corners and a crest on the art window's top edge.
	drawOrnaments(card, theme)
	local o = math.floor(w * (if compact then 0.16 else 0.13))
	local bl, br, crest =
		card.ornaments:FindFirstChild("BottomLeft") :: Frame,
		card.ornaments:FindFirstChild("BottomRight") :: Frame,
		card.ornaments:FindFirstChild("Crest") :: Frame
	place(bl, inset * 0.5, h - inset * 0.5 - o, o, o)
	place(br, w - inset * 0.5 - o, h - inset * 0.5 - o, o, o)
	crest.Visible = not compact
	place(crest, (w - o * 0.8) / 2, artTop - o * 0.5, o * 0.8, o * 0.8)
	bl.Visible, br.Visible = not compact, not compact

	-- School and targets strip.
	local stripTop = artTop + artH + math.floor(h * 0.01)
	local stripH = math.floor(h * (if compact then 0.2 else 0.066))
	local mark = CardTheme.Targets[spell.targeting] or CardTheme.Targets.SingleEnemy
	place(card.strip, pad, stripTop, w - 2 * pad, stripH)
	card.strip.BackgroundColor3 = main:Lerp(hex(theme.dark), 0.55)
	local iconMark = StatusIcons.get(mark.icon) ~= nil -- a tile fills more of the strip than a drawn shape
	local markSize = math.floor(
		stripH
			* (
				if iconMark
					then (if compact
						then SpellCard.TargetIconCompact
						elseif math.floor(stripH * 0.58) >= SpellCard.MinStripText then SpellCard.TargetIconScale
						else SpellCard.TargetIconAlone)
					else (if compact then 0.5 else 0.62)
			)
	)
	drawMarks(card.marks, mark, markSize)
	local rows = SpellDetails.rows(spell)
	if compact then
		-- Phones: the target mark on the left, the card's first number on the right.
		card.marks.Position = UDim2.fromOffset(math.floor(stripH * 0.2), math.floor((stripH - markSize) / 2))
		local first = rows[1]
		card.stripText.Visible = first ~= nil
		card.stripText.Text = if first then first.value else ""
		card.stripText.FontFace = SpellCard.NumberFont
		card.stripText.TextColor3 = hex(theme.ink)
		card.stripText.TextXAlignment = Enum.TextXAlignment.Right
		card.stripText.TextSize = math.floor(stripH * 0.62)
		place(card.stripText, 0, 0, w - 2 * pad - math.floor(stripH * 0.2), stripH)
		card.panel.Visible = false
		card.footer.Visible = false
		return
	end
	local stripTextSize = math.floor(stripH * 0.58)
	local words = `{string.upper(spell.school)} · {string.upper(mark.text)}`
	card.stripText.FontFace = SpellCard.LabelFont
	card.stripText.TextColor3 = hex(theme.ink)
	card.stripText.TextXAlignment = Enum.TextXAlignment.Center
	card.stripText.Visible = stripTextSize >= SpellCard.MinStripText
	card.stripText.Text = words
	card.stripText.TextSize = stripTextSize
	local marksW = card.marks.Size.X.Offset
	card.marks.Position = UDim2.fromOffset(math.floor(stripH * 0.3), math.floor((stripH - markSize) / 2))
	place(card.stripText, marksW + stripH * 0.4, 0, w - 2 * pad - 2 * (marksW + stripH * 0.4), stripH)
	if not card.stripText.Visible then
		card.marks.Position =
			UDim2.fromOffset(math.floor((w - 2 * pad - marksW) / 2), math.floor((stripH - markSize) / 2))
	end

	-- Team-ups along the bottom (names only; the inspection says what each needs).
	local teamUps = SpellDetails.teamUps(spell)
	local footerH = math.floor(h * 0.05)
	card.footer.Visible = #teamUps > 0
	local names = {}
	for _, t in teamUps do
		table.insert(names, string.upper(t.name))
	end
	card.footer.TextColor3 = metal
	-- Names if they fit on one line at a readable size, else how many (the grown card and inspection name them).
	local footerW = w - 2 * pad - o * 1.2
	local joined = table.concat(names, " · ")
	local fits = TextService:GetTextSize(
		joined,
		math.max(9, math.floor(footerH * 0.55)),
		Enum.Font.GothamMedium,
		Vector2.new(10000, 100)
	).X <= footerW
	card.footer.Text = if fits then joined else `{#teamUps} TEAM-UP{if #teamUps == 1 then "" else "S"}`
	local bottom = h - inset - math.floor(h * 0.008)
	if #teamUps > 0 then
		place(card.footer, pad + o * 0.6, bottom - footerH, w - 2 * pad - o * 1.2, footerH)
		bottom -= footerH + math.floor(h * 0.008)
	end

	-- Effect panel.
	local panelTop = stripTop + stripH + math.floor(h * 0.01)
	local panelH = bottom - panelTop
	card.panel.Visible = true
	place(card.panel, pad, panelTop, w - 2 * pad, panelH)
	local n = math.min(#rows, SpellCard.MaxRows)
	local inner = math.max(2, math.floor(panelH * 0.04))
	local rowW = w - 2 * pad - 2 * inner
	local fullH = (panelH - 2 * inner) / math.max(n, 2.2)
	local wordsFit = math.floor(fullH * 0.5) >= SpellCard.MinLabelText
	if wordsFit or n <= 1 then
		local rowH = math.floor(math.min(fullH, (panelH - 2 * inner) / math.max(n, 1)))
		local top = inner + math.floor(((panelH - 2 * inner) - rowH * n) / 2)
		for i, ui in card.rows do
			drawRow(ui, if i <= n then rows[i] else nil, theme, inner, top + (i - 1) * rowH, rowW, rowH, wordsFit)
		end
	else
		-- Small card: icon and number only, two to a line.
		local lines = math.ceil(n / 2)
		local rowH = math.floor(math.min((panelH - 2 * inner) / lines, panelH * 0.5))
		local top = inner + math.floor(((panelH - 2 * inner) - rowH * lines) / 2)
		local colW = math.floor(rowW / 2)
		for i, ui in card.rows do
			local line, col = (i - 1) // 2, (i - 1) % 2
			local single = i == n and n % 2 == 1
			drawRow(
				ui,
				if i <= n then rows[i] else nil,
				theme,
				inner + (if single then colW / 2 else col * colW),
				top + line * rowH,
				colW,
				rowH,
				false
			)
		end
	end
end

-- Draws `spell` at w x h. Layout is redone only when the spell, mode or size change; state is cheap.
function SpellCard.draw(card: Card, spell: Spell, w: number, h: number, mode: Mode, state: State)
	local key = `{spell.id}|{mode}|{math.floor(w)}x{math.floor(h)}`
	if card.key ~= key then
		card.key = key
		layout(card, spell, w, h, mode)
	end
	local theme = CardTheme.get(spell.school)
	card.badgeText.Text = tostring(state.cost or spell.cost)
	if state.affordable then
		card.badgeGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("#FFF1B8")),
			ColorSequenceKeypoint.new(0.5, Color3.fromHex("#E8BE4E")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("#9C6E14")),
		})
		card.badgeStroke.Color = hex(theme.metal)
		card.badgeStroke.Thickness = 2
		card.badgeText.TextColor3 = INK
	else
		card.badgeGradient.Color = ColorSequence.new(Color3.fromHex("#9EA2B0"), Color3.fromHex("#4E5262"))
		card.badgeStroke.Color = Color3.fromHex("#FF5A4E")
		card.badgeStroke.Thickness = 3
		card.badgeText.TextColor3 = Color3.fromHex("#1A1C28")
	end
	card.glow.Visible = state.selected == true
	-- P10p: a reaction it would set off: Ready (setup there now) in gold, Potential (a teammate first) softer.
	local reaction = state.reaction
	card.reactionRing.Visible = reaction ~= nil
	card.reactionTag.Visible = reaction ~= nil and h >= 80
	if reaction then
		local ready = reaction.status == "Ready"
		local o = math.max(3, math.floor(w * 0.035))
		place(card.reactionRing, -o, -o, w + 2 * o, h + 2 * o)
		card.reactionStroke.Color = if ready then GOLD else Color3.fromHex("#C9CEE8")
		card.reactionStroke.Thickness = if ready then 3 else 2
		card.reactionStroke.Transparency = if ready then 0 else 0.3
		card.reactionTag.Text = `{if ready then "READY" else "MAYBE"}: {string.upper(reaction.names)}`
		card.reactionTag.BackgroundColor3 = if ready then GOLD else Color3.fromHex("#3D4363")
		card.reactionTag.TextColor3 = if ready then INK else CREAM
		local tagH = math.max(14, math.floor(h * 0.075))
		card.reactionTag.Size = UDim2.fromOffset(math.floor(w * 0.92), tagH)
		card.reactionTag.Position = UDim2.fromOffset(math.floor(w / 2), 0)
	end
	local dim = not state.affordable or state.dimmed == true
	card.shade.BackgroundTransparency = if dim then 0.45 else 1
	card.badge.ZIndex = if dim then 11 else 8 -- the grey badge stays bright on a dimmed card: it says why
	card.badgeText.ZIndex = card.badge.ZIndex + 1
end

-- The inspection panel: the spell in full words.
export type Details = {
	frame: Frame,
	gradient: UIGradient,
	stroke: UIStroke,
	title: TextLabel,
	header: TextLabel,
	body: TextLabel,
	key: string?,
}

function SpellCard.newDetails(parent: Instance): Details
	local f = frame(
		parent,
		3,
		{ BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1), Visible = false, Name = "CardDetails" }
	)
	corner(f, 0, 12)
	local gradient = make("UIGradient", { Parent = f, Rotation = 90 })
	local stroke = make("UIStroke", { Parent = f, Thickness = 2 })
	make("UIPadding", {
		Parent = f,
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	})
	local title = text(f, 4, SpellCard.TitleFont, CREAM)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Size = UDim2.new(1, 0, 0, 26)
	title.TextSize = 22
	local header = text(f, 4, SpellCard.LabelFont, CREAM)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Position = UDim2.fromOffset(0, 28)
	header.Size = UDim2.new(1, 0, 0, 18)
	header.TextSize = 15
	local body = text(f, 4, SpellCard.BodyFont, CREAM)
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Position = UDim2.fromOffset(0, 52)
	body.Size = UDim2.new(1, 0, 1, -52)
	body.TextWrapped = true
	body.RichText = true
	body.TextScaled = true
	make("UITextSizeConstraint", { Parent = body, MinTextSize = 11, MaxTextSize = 16 })
	return { frame = f, gradient = gradient, stroke = stroke, title = title, header = header, body = body }
end

local function escape(s: string): string
	return (string.gsub(string.gsub(string.gsub(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

-- Every line of SpellDetails.describe, then each reaction: what it needs and what it does (never promised). P10p:
-- `live`: what it would set off right now in this battle (ReactionHints lines), first.
function SpellCard.detailsText(spell: Spell, initiative: boolean?, live: { string }?): (string, string)
	local details = SpellDetails.describe(spell, { initiative = initiative })
	local lines = {}
	for _, line in details.lines do
		table.insert(lines, "• " .. escape(line))
	end
	local speed = SpellSpeed.label(spell)
	if initiative and speed then
		table.insert(lines, `• Acts {escape(string.lower(speed))} when turn order is by initiative`)
	end
	if live and #live > 0 then
		table.insert(lines, "")
		table.insert(lines, "<b>Right now</b>")
		for _, line in live do
			table.insert(lines, "• " .. escape(line))
		end
	end
	local teamUps = SpellDetails.teamUps(spell)
	if #teamUps > 0 then
		table.insert(lines, "")
		table.insert(lines, "<b>Reactions</b>")
		for _, t in teamUps do
			local role = if t.role == "SetsOff" then "Sets off" else "Sets up"
			local kind = if t.category == "Elemental" then "elemental" else "team-up"
			table.insert(lines, `• <b>{escape(t.name)}</b> ({kind}): {role}, {escape(t.need)}. {escape(t.result)}`)
		end
	end
	return details.header, table.concat(lines, "\n")
end

function SpellCard.drawDetails(
	details: Details,
	spell: Spell,
	x: number,
	y: number,
	w: number,
	h: number,
	initiative: boolean?,
	live: { string }?
)
	local f = details.frame
	f.Visible = true
	place(f, x, y, w, h)
	local key = `{spell.id}|{initiative == true}|{if live then table.concat(live, "/") else ""}`
	if details.key == key then
		return
	end
	details.key = key
	local theme = CardTheme.get(spell.school)
	details.gradient.Color = ColorSequence.new(hex(theme.deep), hex(theme.dark))
	details.stroke.Color = hex(theme.metal)
	details.title.Text = spell.displayName
	details.header.TextColor3 = hex(theme.glow)
	local header, body = SpellCard.detailsText(spell, initiative, live)
	details.header.Text = header
	details.body.Text = body
end

return table.freeze(SpellCard)
