--!strict
-- P10k: the school selection screen. Owner: U. One component for every school in SchoolConfig (a new school gets a
-- banner, preview and cards with no UI change): a row of banners (the school's glyph as its emblem, its colors and
-- trim from CardTheme), a large preview (SchoolPreview), the school's name, element and role, one line about it, three
-- traits with icons, ratings worked out from its spells (SchoolProfile), three of its spells as SpellCards, and
-- Explore spells (its unlock list), Choose (an "are you sure" step) and Decide later. Pointing at a banner previews a
-- school; clicking or tapping picks it; only the confirm step chooses. Built once in `parent`; update() on every
-- state change, step() every frame, destroy() when the picker closes.

local GuiService = game:GetService("GuiService")

local CardTheme = require("@game/ReplicatedStorage/Shared/Art/CardTheme")
local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")
local SchoolProfile = require("@game/ReplicatedStorage/Shared/Progression/SchoolProfile")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local StatusIcons = require("@game/ReplicatedStorage/Shared/Art/StatusIcons")
local GlyphSigil = require("./GlyphSigil")
local ProgressState = require("./ProgressState")
local SchoolLayout = require("./SchoolLayout")
local SchoolPreview = require("./SchoolPreview")
local SpellCard = require("./SpellCard")

export type Handlers = {
	hover: (school: string?) -> (),
	select: (school: string) -> (),
	explore: (on: boolean) -> (),
	ask: () -> (),
	cancel: () -> (),
	confirm: () -> (),
	later: () -> (),
}

type Banner = {
	school: string,
	button: TextButton,
	stroke: UIStroke,
	stripe: Frame,
	medal: Frame,
	sigil: GlyphSigil.Sigil?,
	sigilSize: number,
	name: TextLabel,
	role: TextLabel,
	scale: UIScale,
	hovered: boolean,
	chosen: boolean,
}
type Trait = { frame: Frame, badge: Frame, icon: ImageLabel, label: TextLabel }
type Rating = { label: TextLabel, pips: { Frame } }

export type Select = {
	root: Frame,
	handlers: Handlers,
	title: TextLabel,
	banners: { Banner },
	preview: SchoolPreview.Preview,
	name: TextLabel,
	line: TextLabel,
	description: TextLabel,
	traits: { Trait },
	ratings: { Rating },
	cards: { SpellCard.Card },
	showcase: { string },
	later: TextButton,
	explore: TextButton,
	choose: TextButton,
	explorePanel: Frame,
	exploreTitle: TextLabel,
	exploreNote: TextLabel,
	exploreList: ScrollingFrame,
	confirmPanel: Frame,
	confirmTitle: TextLabel,
	confirmBody: TextLabel,
	confirmYes: TextButton,
	confirmNo: TextButton,
	layout: SchoolLayout.Layout?,
	exploring: boolean,
	size: Vector2,
	school: string?,
}

local SchoolSelect = {}

local PARCHMENT = Color3.fromHex("#F2E8D5")
local MIST = Color3.fromHex("#8C93B8")
local SLATE = Color3.fromHex("#2A2E45")
local SLATE_LIGHT = Color3.fromHex("#3D4363")
local NIGHT = Color3.fromHex("#141626")
local GOLD = Color3.fromHex("#E3B341")

local function hex(s: string): Color3
	return Color3.fromHex(s)
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent: Instance, name: string, color: Color3?, bold: boolean?): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.TextColor3 = color or PARCHMENT
	t.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextWrapped = true
	t.Text = ""
	t.Parent = parent
	return t
end

local function button(
	parent: Instance,
	name: string,
	text: string,
	color: Color3,
	ink: Color3,
	onTap: () -> ()
): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = text
	b.BackgroundColor3 = color
	b.TextColor3 = ink
	b.Font = Enum.Font.GothamBold
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b, 8)
	b.Activated:Connect(onTap)
	return b
end

local function place(g: GuiObject, r: SchoolLayout.Rect)
	g.Position = UDim2.fromOffset(r.x, r.y)
	g.Size = UDim2.fromOffset(r.w, r.h)
end

local function iconInto(image: ImageLabel, kind: string)
	local icon = StatusIcons.get(kind)
	image.Visible = icon ~= nil
	if icon then
		image.Image = icon.image
		image.ImageRectOffset = Vector2.new(icon.x, icon.y)
		image.ImageRectSize = Vector2.new(icon.size, icon.size)
	end
end

local function newBanner(sel: Select, school: string): Banner
	local theme = CardTheme.get(school)
	local entry = SchoolConfig.ById[school]
	local b = Instance.new("TextButton")
	b.Name = `Banner{school}`
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Color3.new(1, 1, 1)
	b.Parent = sel.root
	corner(b, 10)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(hex(theme.deep), hex(theme.dark))
	gradient.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = hex(theme.metalDark)
	stroke.Thickness = 1.5
	stroke.Parent = b
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local stripe = Instance.new("Frame")
	stripe.Name = "Stripe"
	stripe.BorderSizePixel = 0
	stripe.BackgroundColor3 = hex(theme.main)
	stripe.Parent = b
	corner(stripe, 10)
	local medal = Instance.new("Frame")
	medal.Name = "Emblem"
	medal.BackgroundColor3 = hex(theme.dark)
	medal.Parent = b
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(0.5, 0)
	mc.Parent = medal
	local ms = Instance.new("UIStroke")
	ms.Color = hex(theme.metal)
	ms.Thickness = 2
	ms.Parent = medal
	local name = label(b, "Name", hex(theme.glow), true)
	name.Text = if entry then entry.displayName else school
	local role = label(b, "Role", hex(theme.ink))
	role.Text = if entry then entry.archetype else ""
	role.TextTransparency = 0.15
	local banner: Banner = {
		school = school,
		button = b,
		stroke = stroke,
		stripe = stripe,
		medal = medal,
		sigil = nil,
		sigilSize = 0,
		name = name,
		role = role,
		scale = scale,
		hovered = false,
		chosen = false,
	}
	b.MouseEnter:Connect(function()
		sel.handlers.hover(school)
	end)
	b.MouseLeave:Connect(function()
		sel.handlers.hover(nil)
	end)
	b.Activated:Connect(function()
		sel.handlers.select(school)
	end)
	return banner
end

function SchoolSelect.new(parent: Instance, handlers: Handlers): Select
	local root = Instance.new("Frame")
	root.Name = "SchoolSelect"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = parent
	local sel: Select = {
		root = root,
		handlers = handlers,
		title = label(root, "Title", PARCHMENT, true),
		banners = {},
		preview = SchoolPreview.new(root),
		name = label(root, "SchoolName", PARCHMENT, true),
		line = label(root, "Role"),
		description = label(root, "Description"),
		traits = {},
		ratings = {},
		cards = {},
		showcase = {},
		later = button(root, "LaterButton", "Decide later", SLATE_LIGHT, PARCHMENT, handlers.later),
		explore = button(root, "ExploreButton", "Explore spells", SLATE_LIGHT, PARCHMENT, function() end),
		choose = button(root, "ChooseButton", "Pick a school", GOLD, NIGHT, handlers.ask),
		explorePanel = Instance.new("Frame"),
		exploreTitle = nil :: any,
		exploreNote = nil :: any,
		exploreList = Instance.new("ScrollingFrame"),
		confirmPanel = Instance.new("Frame"),
		confirmTitle = nil :: any,
		confirmBody = nil :: any,
		confirmYes = nil :: any,
		confirmNo = nil :: any,
		layout = nil,
		exploring = false,
		size = Vector2.zero,
		school = nil,
	}
	sel.title.Text = "Choose your school"
	sel.title.TextXAlignment = Enum.TextXAlignment.Center
	sel.line.RichText = true
	sel.description.TextYAlignment = Enum.TextYAlignment.Top
	sel.explore.Activated:Connect(function()
		handlers.explore(not sel.explorePanel.Visible)
	end)
	for _, school in SchoolConfig.Ids do
		table.insert(sel.banners, newBanner(sel, school))
	end
	for i = 1, 3 do
		local f = Instance.new("Frame")
		f.Name = `Trait{i}`
		f.BackgroundTransparency = 1
		f.Parent = root
		local badge = Instance.new("Frame")
		badge.Name = "Badge"
		badge.Parent = f
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0.5, 0)
		bc.Parent = badge
		local bs = Instance.new("UIStroke")
		bs.Thickness = 1.5
		bs.Parent = badge
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(0.72, 0.72)
		icon.Parent = badge
		table.insert(sel.traits, { frame = f, badge = badge, icon = icon, label = label(f, "Label") })
	end
	for _, role in SchoolProfile.Roles do
		local text = label(root, `Rating{role}`, MIST)
		text.Text = role
		local pips = {}
		for k = 1, SchoolProfile.MaxRating do
			local pip = Instance.new("Frame")
			pip.Name = `Pip{k}`
			pip.BorderSizePixel = 0
			pip.Parent = text
			corner(pip, 2)
			table.insert(pips, pip)
		end
		table.insert(sel.ratings, { label = text, pips = pips })
	end
	for i = 1, 3 do
		local card = SpellCard.new(root, `ShowcaseCard{i}`)
		card.button.Activated:Connect(function()
			handlers.explore(true)
		end)
		table.insert(sel.cards, card)
	end

	-- Explore spells: the school's unlock list over the details.
	local ep = sel.explorePanel
	ep.Name = "ExplorePanel"
	ep.BackgroundColor3 = SLATE
	ep.Visible = false
	ep.ZIndex = 5
	ep.Parent = root
	corner(ep, 10)
	sel.exploreTitle = label(ep, "Title", PARCHMENT, true)
	sel.exploreNote = label(ep, "Note", MIST)
	local list = sel.exploreList
	list.Name = "Spells"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = ep
	local ll = Instance.new("UIListLayout")
	ll.Padding = UDim.new(0, 4)
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Parent = list

	-- The confirm step.
	local cp = sel.confirmPanel
	cp.Name = "ConfirmPanel"
	cp.BackgroundColor3 = NIGHT
	cp.BackgroundTransparency = 0.15
	cp.Size = UDim2.fromScale(1, 1)
	cp.Visible = false
	cp.ZIndex = 10
	cp.Active = true
	cp.Parent = root
	local box = Instance.new("Frame")
	box.Name = "Box"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.new(0.8, 0, 0, 196)
	box.BackgroundColor3 = SLATE
	box.Parent = cp
	corner(box, 12)
	local bsz = Instance.new("UISizeConstraint")
	bsz.MaxSize = Vector2.new(480, 260)
	bsz.Parent = box
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 14), UDim.new(0, 14)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
	pad.Parent = box
	sel.confirmTitle = label(box, "Title", PARCHMENT, true)
	sel.confirmTitle.Size = UDim2.new(1, 0, 0, 28)
	sel.confirmTitle.TextScaled = true
	sel.confirmBody = label(box, "Body", PARCHMENT)
	sel.confirmBody.Position = UDim2.fromOffset(0, 36)
	sel.confirmBody.Size = UDim2.new(1, 0, 1, -36 - 52)
	sel.confirmBody.TextYAlignment = Enum.TextYAlignment.Top
	sel.confirmBody.TextScaled = true
	sel.confirmBody.RichText = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 16
	limit.MinTextSize = 12
	limit.Parent = sel.confirmBody
	sel.confirmNo = button(box, "BackButton", "Back", SLATE_LIGHT, PARCHMENT, handlers.cancel)
	sel.confirmNo.AnchorPoint = Vector2.new(0, 1)
	sel.confirmNo.Position = UDim2.fromScale(0, 1)
	sel.confirmNo.Size = UDim2.new(0.38, 0, 0, 44)
	sel.confirmYes = button(box, "ConfirmButton", "Confirm", GOLD, NIGHT, handlers.confirm)
	sel.confirmYes.AnchorPoint = Vector2.new(1, 1)
	sel.confirmYes.Position = UDim2.fromScale(1, 1)
	sel.confirmYes.Size = UDim2.new(0.58, 0, 0, 44)
	return sel
end

-- The school's details: name, role, line, traits, ratings, cards and unlock list.
local function showSchool(sel: Select, school: string)
	sel.school = school
	local entry = SchoolConfig.ById[school]
	local theme = CardTheme.get(school)
	local main, glow = hex(theme.main), hex(theme.glow)
	sel.name.Text = if entry then entry.displayName else school
	sel.name.TextColor3 = glow
	sel.line.Text = if entry
		then `<font color="#{main:ToHex()}"><b>{entry.archetype}</b></font>   ·   {entry.element} magic`
		else ""
	sel.description.Text = if entry then entry.description else ""
	for i, trait in sel.traits do
		local data = entry and entry.traits[i]
		trait.frame.Visible = data ~= nil
		if data then
			iconInto(trait.icon, data.icon)
			trait.label.Text = data.label
			trait.badge.BackgroundColor3 = hex(theme.deep)
			local s = trait.badge:FindFirstChildOfClass("UIStroke")
			if s then
				s.Color = main
			end
		end
	end
	local ratings = SchoolProfile.ratings(school)
	for i, role in SchoolProfile.Roles do
		for k, pip in sel.ratings[i].pips do
			local on = k <= ratings[role]
			pip.BackgroundColor3 = if on then main else SLATE_LIGHT
			pip.BackgroundTransparency = if on then 0 else 0.3
		end
	end
	sel.showcase = SchoolProfile.showcase(school)
	-- The unlock list.
	sel.exploreTitle.Text = `{if entry then entry.displayName else school} spells`
	sel.exploreNote.Text = "Every wizard can learn every school's spells as they level up. When "
		.. `{ProgressState.wizardOf(school)} learns each of these, and when everyone else does:`
	for _, child in sel.exploreList:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for index, row in SchoolProfile.unlockRows(school) do
		local f = Instance.new("Frame")
		f.Name = row.spellId
		f.LayoutOrder = index
		f.BackgroundColor3 = hex(theme.dark)
		f.Size = UDim2.new(1, -8, 0, 30)
		f.Parent = sel.exploreList
		corner(f, 6)
		local cost = label(f, "Cost", NIGHT, true)
		cost.BackgroundTransparency = 0
		cost.BackgroundColor3 = GOLD
		cost.TextXAlignment = Enum.TextXAlignment.Center
		cost.Text = tostring(row.cost)
		cost.Position = UDim2.fromOffset(6, 5)
		cost.Size = UDim2.fromOffset(20, 20)
		corner(cost, 10)
		local name = label(f, "Name", PARCHMENT, true)
		name.Text = row.name
		name.Position = UDim2.fromOffset(34, 0)
		name.Size = UDim2.new(0.55, -34, 1, 0)
		local level = label(f, "Level", glow, true)
		level.Text = `Level {row.level}`
		level.TextXAlignment = Enum.TextXAlignment.Right
		level.Position = UDim2.fromScale(0.55, 0)
		level.Size = UDim2.fromScale(0.22, 1)
		local others = label(f, "Others", MIST)
		others.Text = `others: {row.others}`
		others.TextXAlignment = Enum.TextXAlignment.Right
		others.Position = UDim2.fromScale(0.77, 0)
		others.Size = UDim2.new(0.23, -8, 1, 0)
	end
end

local function drawCards(sel: Select)
	local L = sel.layout
	if not L then
		return
	end
	for i, card in sel.cards do
		local spell = sel.showcase[i] and SpellConfig.get(sel.showcase[i])
		local r = L.cards[i]
		local shown = spell ~= nil and r.h >= 40
		card.button.Visible = shown and not sel.exploring -- the spell list covers them
		if spell and shown then
			place(card.button, r)
			SpellCard.draw(card, spell, r.w, r.h, L.cardMode, { affordable = true })
		end
	end
end

local function applyLayout(sel: Select, L: SchoolLayout.Layout)
	sel.layout = L
	local T = L.text
	sel.title.Visible = L.title ~= nil
	if L.title then
		place(sel.title, L.title)
		sel.title.TextSize = T.title
	end
	for i, banner in sel.banners do
		local r = L.banners[i]
		place(banner.button, r)
		banner.stripe.Size = UDim2.new(1, 0, 0, 6)
		local e = L.emblem
		if L.compact then
			banner.medal.Position = UDim2.fromOffset(6, (r.h - e) / 2)
			banner.name.Position = UDim2.fromOffset(e + 12, 6)
			banner.name.Size = UDim2.new(1, -(e + 14), 0, T.line + 2)
			banner.role.Position = UDim2.fromOffset(e + 12, 8 + T.line)
			banner.role.Size = UDim2.new(1, -(e + 14), 0, T.small)
			banner.name.TextXAlignment, banner.role.TextXAlignment = Enum.TextXAlignment.Left, Enum.TextXAlignment.Left
		else
			banner.medal.Position = UDim2.fromOffset((r.w - e) / 2, 9)
			banner.name.Position = UDim2.fromOffset(4, e + 13)
			banner.name.Size = UDim2.new(1, -8, 0, T.line + 2)
			banner.role.Position = UDim2.fromOffset(4, e + 15 + T.line)
			banner.role.Size = UDim2.new(1, -8, 0, T.small)
			banner.name.TextXAlignment, banner.role.TextXAlignment =
				Enum.TextXAlignment.Center, Enum.TextXAlignment.Center
		end
		banner.medal.Size = UDim2.fromOffset(e, e)
		banner.name.TextSize, banner.role.TextSize = T.line + 1, T.small
		if banner.sigilSize ~= e then
			if banner.sigil then
				banner.sigil.holder:Destroy()
			end
			local theme = CardTheme.get(banner.school)
			local size = math.floor(e * 0.7)
			banner.sigil = GlyphSigil.build(banner.medal, banner.school, size, math.max(1.5, e / 22), hex(theme.metal))
			local holder = (banner.sigil :: GlyphSigil.Sigil).holder
			holder.AnchorPoint = Vector2.new(0.5, 0.5)
			holder.Position = UDim2.fromScale(0.5, 0.5)
			banner.sigilSize = e
		end
	end
	place(sel.preview.root, L.preview)
	place(sel.name, L.name)
	sel.name.TextSize = T.name
	place(sel.line, L.line)
	sel.line.TextSize = T.line
	place(sel.description, L.description)
	sel.description.TextSize = T.body
	for i, trait in sel.traits do
		local r = L.traits[i]
		place(trait.frame, r)
		trait.badge.Size = UDim2.fromOffset(r.h, r.h)
		trait.label.Position = UDim2.fromOffset(r.h + 6, 0)
		trait.label.Size = UDim2.new(1, -(r.h + 6), 1, 0)
		trait.label.TextSize = T.small
		trait.label.Font = Enum.Font.GothamBold
	end
	for i, rating in sel.ratings do
		local r = L.ratings[i]
		place(rating.label, r)
		rating.label.TextSize = T.small
		local pw, ph = math.max(6, math.floor(r.w * 0.07)), math.max(5, math.floor(r.h * 0.45))
		for k, pip in rating.pips do
			pip.AnchorPoint = Vector2.new(0, 0.5)
			pip.Position = UDim2.new(0.42, (k - 1) * (pw + 3), 0.5, 0)
			pip.Size = UDim2.fromOffset(pw, ph)
		end
	end
	drawCards(sel)
	for _, b in { sel.later, sel.explore, sel.choose } do
		b.TextSize = T.line
	end
	place(sel.later, L.later)
	place(sel.explore, L.explore)
	place(sel.choose, L.choose)
	-- The unlock list covers the details column.
	local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
	for _, r in { L.name, L.line, L.description, L.traits[1], L.ratings[1], L.cards[1], L.cards[#L.cards] } do
		left, top = math.min(left, r.x), math.min(top, r.y)
		right, bottom = math.max(right, r.x + r.w), math.max(bottom, r.y + r.h)
	end
	place(sel.explorePanel, { x = left - 4, y = top - 4, w = right - left + 8, h = bottom - top + 8 }) -- over trims too
	sel.exploreTitle.Position = UDim2.fromOffset(12, 8)
	sel.exploreTitle.Size = UDim2.new(1, -24, 0, T.name)
	sel.exploreTitle.TextSize = T.name - 4
	sel.exploreNote.Position = UDim2.fromOffset(12, 12 + T.name)
	sel.exploreNote.Size = UDim2.new(1, -24, 0, T.small * 2 + 4)
	sel.exploreNote.TextSize = T.small
	local listTop = 20 + T.name + T.small * 2
	sel.exploreList.Position = UDim2.fromOffset(8, listTop)
	sel.exploreList.Size = UDim2.new(1, -12, 1, -listTop - 8)
	for _, row in sel.exploreList:GetChildren() do
		if row:IsA("Frame") then
			for _, t in row:GetChildren() do
				if t:IsA("TextLabel") then
					t.TextSize = T.small
				end
			end
		end
	end
	sel.confirmTitle.TextSize = T.name - 6
	sel.confirmYes.TextSize, sel.confirmNo.TextSize = T.line, T.line
end

-- On every state change.
function SchoolSelect.update(sel: Select, state: ProgressState.State, now: number)
	local picker = state.picker
	local school = ProgressState.previewSchool(state)
	if school ~= sel.school then
		showSchool(sel, school)
		drawCards(sel)
		if sel.layout then
			applyLayout(sel, sel.layout) -- the new unlock rows get their text size
		end
		SchoolPreview.setSchool(sel.preview, school, now)
	end
	for _, banner in sel.banners do
		local theme = CardTheme.get(banner.school)
		banner.chosen = picker.choice == banner.school
		banner.hovered = picker.hover == banner.school
		banner.stroke.Color = if banner.chosen then hex(theme.glow) else hex(theme.metalDark)
		banner.stroke.Thickness = if banner.chosen then 3 else 1.5
	end
	local waiting = ProgressState.choosingSchool(state, now)
	local choice = picker.choice
	sel.choose.Text = if choice then `Choose {choice}` else "Pick a school"
	sel.choose.Active = choice ~= nil
	sel.choose.AutoButtonColor = choice ~= nil
	sel.choose.BackgroundTransparency = if choice then 0 else 0.5
	sel.explorePanel.Visible = picker.exploring
	if sel.exploring ~= picker.exploring then
		sel.exploring = picker.exploring
		drawCards(sel)
	end
	sel.explore.Text = if picker.exploring then "Hide spells" else "Explore spells"
	sel.confirmPanel.Visible = picker.confirming and choice ~= nil
	if choice then
		sel.confirmTitle.Text = `Become {ProgressState.wizardOf(choice)}?`
		sel.confirmTitle.TextColor3 = hex(CardTheme.get(choice).glow)
		sel.confirmBody.Text = "<b>This choice is permanent.</b> Your school decides which spells you learn first: "
			.. `{choice} spells come sooner. You can still learn spells from every school as you level up.`
	end
	sel.confirmYes.Text = if waiting then "Joining..." else "Confirm"
	sel.confirmYes.Active = not waiting
	sel.confirmYes.BackgroundTransparency = if waiting then 0.5 else 0
end

-- Every frame while open: the layout follows the panel's size; the preview and banners animate.
function SchoolSelect.step(sel: Select, now: number)
	local size = sel.root.AbsoluteSize
	if size ~= sel.size and size.X > 0 and size.Y > 0 then
		sel.size = size
		applyLayout(sel, SchoolLayout.compute(size.X, size.Y, #sel.banners))
	end
	local reduce = GuiService.ReducedMotionEnabled
	for _, banner in sel.banners do
		local goal = if banner.hovered or banner.chosen then 1.04 else 1
		local s = banner.scale.Scale
		banner.scale.Scale = if reduce then goal else s + (goal - s) * 0.25
	end
	SchoolPreview.step(sel.preview, now, reduce)
end

function SchoolSelect.destroy(sel: Select)
	SchoolPreview.destroy(sel.preview)
	sel.root:Destroy()
end

return table.freeze(SchoolSelect)
