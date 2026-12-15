--!strict
-- Battle HUD drawing (U10). Owner: U. Turns a BattleState view into GUI objects, laid out by HudLayout and
-- colored by the A00 palette. Holds no game logic: taps go straight to the handlers.
-- Built once, then updated in place every frame; re-laid out when the screen size or party size changes.

local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local HudLayout = require("./HudLayout")
local StatusChips = require("./StatusChips")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local StatusIcons = require("@game/ReplicatedStorage/Shared/Art/StatusIcons")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SpellCard = require("./SpellCard")

type View = any -- BattleState.View (kept loose to avoid a require cycle through types)

export type Handlers = {
	onCard: (cardId: string) -> (),
	onHover: ((cardId: string?) -> ())?, -- P8a: desktop: the mouse entered (id) or left (nil) a card
	onHoverRow: ((participantId: string?) -> ())?, -- P8b: desktop: the mouse entered (id) or left (nil) a row
	onHoldRow: ((participantId: string?) -> ())?, -- P8b: a row was held down (id) or let go (nil)
	onHoldCard: ((cardId: string?) -> ())?, -- P8f: a card was held down by touch (id) or let go (nil)
	onTarget: (participantId: string) -> (),
	onPass: () -> (),
	onDiscard: (() -> ())?, -- P15: discard the selected card (finite decks)
	onDeck: (() -> ())?, -- P15: open or close the deck list
	onWand: (() -> ())?, -- P17: pick or put down the wand
	onRematch: () -> (),
	onLeave: () -> (),
	onLog: (() -> ())?, -- P8c: open or close the full battle log
	onCamera: (() -> ())?, -- P8e: step the battle camera setting (Full, Minimal, Off)
}

-- P8b: one status chip: a small panel with a color bar and short text.
-- A batch 6: a chip's status icon (once the sheet is uploaded) with its stack and rounds badges.
type ChipUi = { frame: Frame, bar: Frame, text: TextLabel, icon: ImageLabel, count: TextLabel, rounds: TextLabel }

type RowUi = {
	button: TextButton,
	name: TextLabel,
	bar: Frame,
	fill: Frame,
	health: TextLabel,
	tag: TextLabel, -- P17: dense rows: energy (players) or how many effects (enemies), right of the name
	status: Frame, -- P8b: holds the chips
	chips: { ChipUi },
	stroke: UIStroke,
	press: {}?, -- P8b: the current touch, until it ends
	held: boolean, -- P8b: that touch became a hold: it doesn't target
}
-- P8f: a hand slot: its SpellCard, where it is drawn now (eased toward where it should be) and its touch hold.
type CardUi = {
	card: SpellCard.Card,
	button: TextButton,
	scale: UIScale,
	shown: { x: number, y: number, rot: number, scale: number }?,
	cardId: string?,
	size: Vector2?,
	press: {}?,
	held: boolean,
}

export type Hud = {
	gui: ScreenGui,
	root: Frame,
	handlers: Handlers,
	topBar: TextLabel,
	hint: TextLabel,
	log: TextLabel,
	logToggle: TextButton, -- P8c: invisible, over the top bar
	logPanel: Frame, -- P8c: the full log
	logScroll: ScrollingFrame,
	logText: TextLabel,
	logClose: TextButton,
	cameraButton: TextButton, -- P8e: the camera setting, in the log panel's header
	logCount: number, -- P8c: lines shown in logText (scrolls to the end when it grows)
	summary: TextLabel, -- P8c: the banner's numbers
	inspect: Frame, -- P8b: fighter details panel (P8a2: card details are on the enlarged card)
	inspectTitle: TextLabel,
	inspectHeader: TextLabel,
	inspectBody: TextLabel,
	pass: TextButton,
	discard: TextButton, -- P15
	deck: TextButton, -- P15: the deck counter
	wand: TextButton, -- P17: the wand (BattleRules.Wand)
	dense: boolean, -- P17: short rows (phones, 3-4 a side)
	banner: Frame,
	bannerText: TextLabel,
	rematch: TextButton,
	leave: TextButton,
	party: { RowUi },
	enemies: { RowUi },
	cards: { CardUi },
	cardIds: { string },
	hoverIndex: number?, -- P8a2: the card the mouse last entered
	cardDetails: SpellCard.Details, -- P8f: the inspected card's full details
	lastDraw: number, -- P8f: os.clock() of the last render (eases the hand)
	rowIds: { [TextButton]: string },
	layoutKey: string,
	layout: HudLayout.Layout?,
	compact: boolean,
	textScale: number, -- P8d: the layout's room for text (1 = default)
	chipHeight: number, -- P8d
	textSizes: { [UITextSizeConstraint]: number }, -- P8d: shrink-to-fit labels and their default largest size
	-- A batch 7: a team-up or boss phase callout over the arena, its rim in the two schools' colors.
	callout: Frame,
	calloutText: TextLabel,
	calloutGradient: UIGradient,
	calloutStroke: UIStroke,
	calloutScale: UIScale,
}

local BattleHud = {}

BattleHud.FanDegrees = 2.5 -- P8f: each resting card turns this much more from the middle of the hand
BattleHud.FanDrop = 2 -- P8f: px per step from the middle, squared: the middle cards ride a gentle arc up
BattleHud.SelectedLift = 14 -- P8f: px a picked card rises
BattleHud.LoweredShare = 0.72 -- P8f: while spells play out the hand sinks by this share of a card
BattleHud.EaseRate = 14 -- P8f: per second; how fast cards move to where they belong
BattleHud.HoldSeconds = 0.35 -- P8b: a press this long on a row shows the fighter's details instead of targeting
BattleHud.ChipHeight = 17 -- P8b
BattleHud.ChipGap = 4
BattleHud.ShortChipsBelow = 240 -- P8b: rows narrower than this (px of chips) use the short words
BattleHud.ChipPadding = 11 -- px around a chip's text: 3 for the color bar, 4 each side

-- P8d: the player's Text Size setting as room for text (HudLayout.TextScales), 1 if unavailable.
local function preferredTextScale(): number
	local ok, size = pcall(function()
		return (GuiService :: any).PreferredTextSize
	end)
	return if ok and size then HudLayout.TextScales[size.Name] or 1 else 1
end

-- P8d: the player's Background Transparency setting: 1 = as designed, 0 = fully solid panels.
local function preferredTransparency(): number
	local ok, value = pcall(function()
		return (GuiService :: any).PreferredTransparency
	end)
	return if ok and type(value) == "number" then math.clamp(value, 0, 1) else 1
end

-- P8d: a background's transparency after the player's setting (more solid when they ask for it).
local function backdrop(base: number): number
	return base * preferredTransparency()
end

-- The player's "reduce motion" setting (U22): when on, no timer pulse and no card shake.
local function motionAllowed(): boolean
	local ok, reduced = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return not (ok and reduced == true)
end

local function color(name: string): Color3
	return Palette.color(name)
end

local function make(className: string, props: { [string]: any }, children: { Instance }?): any
	local instance = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	instance.Parent = props.Parent
	return instance
end

local function label(props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextColor3 = color("Parchment"),
		TextSize = 16,
		TextWrapped = true,
	}
	for key, value in props do
		base[key] = value
	end
	return make("TextLabel", base)
end

local function corner(radius: number): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, radius) })
end

local function place(instance: GuiObject, rect: HudLayout.Rect)
	instance.Position = UDim2.fromOffset(rect.x, rect.y)
	instance.Size = UDim2.fromOffset(rect.w, rect.h)
end

-- Row parts are placed in pixels (name, then bar with health, then status), so every line is a full 14 px tall
-- on the 52 px phone rows too (ALL11 phone test: status and health were clipped on a Galaxy A06).
local function makeRow(hud: Hud, parent: Instance): RowUi
	local button: TextButton = make("TextButton", {
		Parent = parent,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = color("Slate"),
		BackgroundTransparency = 0.1,
	}, { corner(8) })
	local stroke: UIStroke = make("UIStroke", {
		Parent = button,
		Thickness = 2,
		Color = color("Gold"),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Enabled = false,
	})
	local name = label({
		Parent = button,
		Position = UDim2.fromOffset(8, 2),
		Size = UDim2.new(1, -16, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
	})
	local bar = make("Frame", {
		Parent = button,
		Position = UDim2.fromOffset(8, 22),
		Size = UDim2.new(0.4, 0, 0, 10),
		BackgroundColor3 = color("Night"),
	}, { corner(4) })
	local fill = make("Frame", {
		Parent = bar,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color("Health"),
	}, { corner(4) })
	local health = label({
		Parent = button,
		Position = UDim2.new(0.45, 4, 0, 18),
		Size = UDim2.new(0.55, -12, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = 14,
	})
	local tag = label({
		Parent = button,
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamBold,
		TextColor3 = color("Gold"),
		TextWrapped = false,
		Visible = false,
	})
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local status: Frame = make("Frame", {
		Parent = button,
		Position = UDim2.new(0, 8, 1, -19),
		Size = UDim2.new(1, -16, 0, BattleHud.ChipHeight),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	})
	local row: RowUi
	button.Activated:Connect(function()
		if row.held then -- P8b: a hold only inspects
			row.held = false
			return
		end
		local id = hud.rowIds[button]
		if id then
			hud.handlers.onTarget(id)
		end
	end)
	-- P8b: desktop hover and touch hold show the fighter's details.
	button.MouseEnter:Connect(function()
		local onHover, id = hud.handlers.onHoverRow, hud.rowIds[button]
		if onHover and id then
			onHover(id)
		end
	end)
	button.MouseLeave:Connect(function()
		local onHover = hud.handlers.onHoverRow
		if onHover then
			onHover(nil)
		end
	end)
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local press = {}
		row.press, row.held = press, false
		task.delay(BattleHud.HoldSeconds, function()
			local onHold, id = hud.handlers.onHoldRow, hud.rowIds[button]
			if row.press == press and onHold and id then
				row.held = true
				onHold(id)
			end
		end)
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		row.press = nil
		local onHold = hud.handlers.onHoldRow
		if row.held and onHold then
			onHold(nil)
		end
	end)
	-- Names make the HUD readable in the Explorer and reachable by automated playtests.
	name.Name, bar.Name, fill.Name, health.Name, status.Name = "Name", "HealthBar", "HealthFill", "Health", "Status"
	row = {
		button = button,
		name = name,
		tag = tag,
		bar = bar,
		fill = fill,
		health = health,
		status = status,
		chips = {},
		stroke = stroke,
		press = nil,
		held = false,
	}
	return row
end

local function makeCard(hud: Hud, index: number): CardUi
	local card = SpellCard.new(hud.root, `Card{index}`)
	local button = card.button
	button.AnchorPoint = Vector2.new(0.5, 1) -- placed by its bottom middle: grows and turns out of the hand
	local scale = Instance.new("UIScale")
	scale.Parent = button
	local ui: CardUi = { card = card, button = button, scale = scale, held = false }
	-- P8a2: a tap picks the card (it grows to show its effects); tapping the grown card is tapping that card. P8f: a
	-- touch held down shows its details instead and does not pick it.
	button.Activated:Connect(function()
		if ui.held then
			ui.held = false
			return
		end
		local id = hud.cardIds[index]
		if id then
			hud.handlers.onCard(id)
		end
	end)
	-- P8a: desktop hover grows the card too (P8a2), so a mouse player can read before choosing. Touch screens can
	-- report a stray MouseEnter, so only a mouse counts. Leaving clears only this card's hover: a grown card overlaps
	-- its neighbours, and entering the next card can arrive before leaving this one.
	button.MouseEnter:Connect(function()
		local onHover, id = hud.handlers.onHover, hud.cardIds[index]
		if onHover and id and UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then
			hud.hoverIndex = index
			onHover(id)
		end
	end)
	button.MouseLeave:Connect(function()
		local onHover = hud.handlers.onHover
		if onHover and hud.hoverIndex == index then
			hud.hoverIndex = nil
			onHover(nil)
		end
	end)
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local press = {}
		ui.press, ui.held = press, false
		task.delay(BattleHud.HoldSeconds, function()
			local onHold, id = hud.handlers.onHoldCard, hud.cardIds[index]
			if ui.press == press and onHold and id then
				ui.held = true
				onHold(id)
			end
		end)
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		ui.press = nil
		local onHold = hud.handlers.onHoldCard
		if ui.held and onHold then
			onHold(nil)
		end
	end)
	return ui
end

function BattleHud.new(playerGui: Instance, handlers: Handlers): Hud
	local gui: ScreenGui = make("ScreenGui", {
		Name = "ArcaneBattleHud",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
	local root: Frame = make("Frame", { Parent = gui, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })

	local hud: Hud = {
		gui = gui,
		root = root,
		handlers = handlers,
		topBar = label({
			Parent = root,
			BackgroundTransparency = 0.15,
			BackgroundColor3 = color("Night"),
			Font = Enum.Font.GothamBold,
		}),
		hint = label({
			Parent = root,
			TextColor3 = color("Gold"),
			Font = Enum.Font.GothamBold,
			TextStrokeTransparency = 0.3, -- readable over the arena and the character (ALL11 phone test)
		}),
		log = label({
			Parent = root,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextSize = 14,
			TextStrokeTransparency = 0.4,
		}),
		logToggle = make("TextButton", {
			Parent = root,
			Text = "",
			BackgroundTransparency = 1,
			ZIndex = 2,
		}),
		logPanel = make("Frame", {
			Parent = root,
			BackgroundColor3 = color("Night"),
			BackgroundTransparency = 0.05,
			Visible = false,
			ZIndex = 3,
		}, { corner(10) }),
		logScroll = nil :: any,
		logText = nil :: any,
		logClose = nil :: any,
		cameraButton = nil :: any,
		logCount = 0,
		summary = nil :: any,
		inspect = make("Frame", {
			Parent = root,
			BackgroundColor3 = color("Night"),
			BackgroundTransparency = 0.08,
			Visible = false,
			ZIndex = 4,
		}, { corner(10) }),
		inspectTitle = nil :: any,
		inspectHeader = nil :: any,
		inspectBody = nil :: any,
		pass = make("TextButton", {
			Parent = root,
			Text = "PASS",
			Font = Enum.Font.GothamBold,
			TextSize = 18,
			TextColor3 = color("Night"),
			BackgroundColor3 = color("Gold"),
		}, { corner(10) }),
		discard = make("TextButton", {
			Parent = root,
			Text = "DISCARD",
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = color("Parchment"),
			BackgroundColor3 = color("Night"),
			BackgroundTransparency = 0.1,
			Visible = false,
		}, { corner(10) }),
		wand = make("TextButton", {
			Parent = root,
			Text = "WAND",
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextColor3 = color("Parchment"),
			BackgroundColor3 = color("Night"),
			BackgroundTransparency = 0.1,
			Visible = false,
		}, { corner(8) }),
		deck = make("TextButton", {
			Parent = root,
			Text = "",
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextColor3 = color("Parchment"),
			BackgroundColor3 = color("Night"),
			BackgroundTransparency = 0.25,
			Visible = false,
		}, { corner(8) }),
		banner = make("Frame", {
			Parent = root,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromOffset(320, 160),
			BackgroundColor3 = color("Night"),
			BackgroundTransparency = 0.05,
			Visible = false,
			ZIndex = 5,
		}, { corner(14) }),
		bannerText = nil :: any,
		rematch = nil :: any,
		leave = nil :: any,
		party = {},
		enemies = {},
		cards = {},
		cardIds = {},
		hoverIndex = nil,
		cardDetails = nil :: any,
		lastDraw = os.clock(),
		rowIds = {},
		layoutKey = "",
		layout = nil,
		compact = false,
		dense = false, -- P17
		textScale = 1,
		chipHeight = BattleHud.ChipHeight,
		textSizes = {},
	}
	corner(6).Parent = hud.topBar
	-- P8c: "· Log ▾" makes the line longer: shrink to fit, never below 14 px.
	hud.topBar.TextScaled = true
	hud.textSizes[make(
		"UITextSizeConstraint",
		{ Parent = hud.topBar, MinTextSize = HudLayout.Rules.MinTextSize, MaxTextSize = 16 }
	)] =
		16
	-- The hint sits between the side panels, which is narrow on phones: long hints shrink down to 14 px, never below.
	hud.hint.TextScaled = true
	hud.textSizes[make(
		"UITextSizeConstraint",
		{ Parent = hud.hint, MinTextSize = HudLayout.Rules.MinTextSize, MaxTextSize = 16 }
	)] =
		16
	-- A batch 7: the callout.
	hud.callout = make("Frame", {
		Parent = root,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = color("Night"),
		BackgroundTransparency = 0.2,
		Visible = false,
		ZIndex = 4,
	}, { corner(12) })
	hud.calloutStroke = make("UIStroke", { Parent = hud.callout, Thickness = 2.5, Color = Color3.new(1, 1, 1) })
	hud.calloutGradient = make("UIGradient", { Parent = hud.calloutStroke })
	hud.calloutScale = make("UIScale", { Parent = hud.callout })
	hud.calloutText = label({
		Parent = hud.callout,
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextWrapped = false,
		TextColor3 = color("Parchment"),
		TextStrokeTransparency = 0.4,
		ZIndex = 5,
	})
	make("UIPadding", {
		Parent = hud.calloutText,
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
	})
	hud.callout.Name, hud.calloutText.Name = "Callout", "Text"
	root.Name = "Root"
	hud.topBar.Name, hud.hint.Name, hud.log.Name = "TopBar", "Hint", "Log"
	hud.pass.Name, hud.banner.Name = "PassButton", "Banner"
	hud.discard.Name, hud.deck.Name = "DiscardButton", "DeckCounter" -- P15
	hud.wand.Name = "WandButton" -- P17
	make("UITextSizeConstraint", { Parent = hud.wand, MinTextSize = 11, MaxTextSize = 16 })
	make("UIPadding", { Parent = hud.wand, PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) })
	make("UIStroke", { Parent = hud.wand, Color = color("Arcane"), Thickness = 2, Enabled = false })
	make("UITextSizeConstraint", { Parent = hud.deck, MinTextSize = 11, MaxTextSize = 15 })
	make("UIPadding", { Parent = hud.deck, PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) })
	hud.bannerText = label({
		Parent = hud.banner,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 56),
		TextSize = 40,
		Font = Enum.Font.GothamBold,
		TextColor3 = color("Gold"),
		ZIndex = 6,
	})
	hud.rematch = make("TextButton", {
		Parent = hud.banner,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, -76, 0, 88),
		Size = UDim2.fromOffset(140, 52),
		TextWrapped = true,
		Text = "Rematch",
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextColor3 = color("Night"),
		BackgroundColor3 = color("Gold"),
		ZIndex = 6,
	}, { corner(10) })
	-- Leave: back to where the fight started, without waiting out the rematch window (T21).
	hud.leave = make("TextButton", {
		Parent = hud.banner,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 76, 0, 88),
		Size = UDim2.fromOffset(140, 52),
		Text = "Leave",
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextColor3 = color("Parchment"),
		BackgroundColor3 = color("SlateLight"),
		ZIndex = 6,
	}, { corner(10) })

	-- P8b: the fighter details panel: name, a header line, then one line per status (P8a2: cards draw their own).
	make("UIPadding", {
		Parent = hud.inspect,
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
	})
	hud.inspectTitle = label({
		Parent = hud.inspect,
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = color("Gold"),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
	})
	hud.inspectHeader = label({
		Parent = hud.inspect,
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 14,
		TextColor3 = color("Mist"),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
	})
	hud.inspectBody = label({
		Parent = hud.inspect,
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		TextColor3 = color("Parchment"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextScaled = true,
		ZIndex = 5,
	})
	hud.textSizes[make(
		"UITextSizeConstraint",
		{ Parent = hud.inspectBody, MinTextSize = HudLayout.Rules.MinTextSize, MaxTextSize = 15 }
	)] =
		15
	hud.inspect.Name, hud.inspectTitle.Name = "Inspect", "InspectTitle"
	hud.inspectHeader.Name, hud.inspectBody.Name = "InspectHeader", "InspectBody"
	-- P8c: the full log: a title, Close, and every line so far in a scrolling list.
	label({
		Parent = hud.logPanel,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -200, 0, 36),
		Text = "Battle log",
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = color("Gold"),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
	}).Name =
		"LogTitle"
	hud.logClose = make("TextButton", {
		Parent = hud.logPanel,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 0),
		Size = UDim2.fromOffset(56, HudLayout.Rules.MinTouchTarget),
		Text = "Close",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = color("Parchment"),
		BackgroundTransparency = 1,
		ZIndex = 4,
	})
	-- P8e: the battle camera setting, beside Close (each tap steps Full, Minimal, Off; saved with progress).
	hud.cameraButton = make("TextButton", {
		Parent = hud.logPanel,
		Name = "CameraSetting",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -64, 0, 0),
		Size = UDim2.fromOffset(128, HudLayout.Rules.MinTouchTarget),
		Text = "Camera: Full",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = color("Gold"),
		BackgroundTransparency = 1,
		ZIndex = 4,
	})
	hud.cameraButton.Activated:Connect(function()
		local onCamera = handlers.onCamera
		if onCamera then
			onCamera()
		end
	end)
	hud.logScroll = make("ScrollingFrame", {
		Parent = hud.logPanel,
		Position = UDim2.fromOffset(10, HudLayout.Rules.MinTouchTarget),
		Size = UDim2.new(1, -16, 1, -HudLayout.Rules.MinTouchTarget - 6),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 4,
	})
	hud.logText = label({
		Parent = hud.logScroll,
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = 14,
		TextWrapped = true,
		TextColor3 = color("Parchment"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 4,
	})
	hud.logToggle.Name, hud.logPanel.Name, hud.logClose.Name = "LogToggle", "LogPanel", "LogClose"
	hud.logScroll.Name, hud.logText.Name = "LogScroll", "LogText"
	hud.logToggle.Activated:Connect(function()
		local onLog = handlers.onLog
		if onLog then
			onLog()
		end
	end)
	hud.logClose.Activated:Connect(function()
		local onLog = handlers.onLog
		if onLog then
			onLog()
		end
	end)
	-- P8c: the banner's numbers, between the title and the buttons.
	hud.summary = label({
		Parent = hud.banner,
		Position = UDim2.fromOffset(12, 74),
		Size = UDim2.new(1, -24, 0, 0),
		TextSize = 14,
		TextWrapped = true,
		TextColor3 = color("Parchment"),
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 6,
	})
	hud.summary.Name = "Summary"
	hud.bannerText.Name, hud.rematch.Name = "BannerText", "RematchButton"
	hud.leave.Name = "LeaveButton"

	hud.pass.Activated:Connect(function()
		handlers.onPass()
	end)
	hud.discard.Activated:Connect(function() -- P15
		if handlers.onDiscard then
			handlers.onDiscard()
		end
	end)
	hud.deck.Activated:Connect(function()
		if handlers.onDeck then
			handlers.onDeck()
		end
	end)
	hud.wand.Activated:Connect(function() -- P17
		if handlers.onWand then
			handlers.onWand()
		end
	end)
	hud.rematch.Activated:Connect(function()
		handlers.onRematch()
	end)
	hud.leave.Activated:Connect(function()
		handlers.onLeave()
	end)
	for index = 1, HudLayout.Rules.MaxHandCards do
		hud.cards[index] = makeCard(hud, index)
	end
	hud.cardDetails = SpellCard.newDetails(hud.root)

	gui.Parent = playerGui
	return hud
end

-- P8b: a chip's width for its text at the chip text size (cached: the HUD redraws every frame).
local chipWidths: { [string]: number } = {}
local function chipWidth(text: string): number
	local cached = chipWidths[text]
	if cached then
		return cached
	end
	local size = TextService:GetTextSize(text, 14, Enum.Font.Gotham, Vector2.new(1000, 100))
	local width = math.ceil(size.X) + BattleHud.ChipPadding
	chipWidths[text] = width
	return width
end

-- P8d: a row's insides, spaced for the text room `s`: name, health bar and health, then the chips at the bottom.
local function layoutRow(row: RowUi, s: number, chipHeight: number, dense: boolean)
	row.status.Visible = not dense
	row.tag.Visible = dense
	row.name.TextWrapped = not dense -- dense: one line, cut short with "..." (hold the row for the full name)
	row.tag.TextSize = math.floor(13 * s)
	if dense then
		-- P17: two lines: the name, with energy (players) or how many effects (enemies; hold the row for them all) at
		-- its right, then bar and health.
		local line = math.floor(HudLayout.Rules.DenseLine * s)
		row.name.Position = UDim2.fromOffset(8, 1)
		row.name.Size = UDim2.new(0.62, -10, 0, line)
		row.tag.Position = UDim2.new(0.62, 0, 0, 1)
		row.tag.Size = UDim2.new(0.38, -8, 0, line)
		row.bar.Position = UDim2.fromOffset(8, line + 1 + math.floor((line - 10) / 2))
		row.health.Position = UDim2.new(0.45, 4, 0, line + 1)
		row.health.Size = UDim2.new(0.55, -12, 0, line)
		return
	end
	local line = math.floor(18 * s)
	row.name.Position = UDim2.fromOffset(8, 2)
	row.name.Size = UDim2.new(1, -16, 0, line)
	row.bar.Position = UDim2.fromOffset(8, line + 4)
	row.health.Position = UDim2.new(0.45, 4, 0, line)
	row.health.Size = UDim2.new(0.55, -12, 0, math.floor(16 * s))
	row.status.Position = UDim2.new(0, 8, 1, -(chipHeight + 2))
	row.status.Size = UDim2.new(1, -16, 0, chipHeight)
end

local function relayout(hud: Hud, partyCount: number, enemyCount: number)
	local size = hud.root.AbsoluteSize
	local wanted = preferredTextScale()
	local key = `{size.X}x{size.Y}:{partyCount}:{enemyCount}:{wanted}`
	if key == hud.layoutKey or size.X < 1 then
		return
	end
	hud.layoutKey = key
	local layout =
		HudLayout.compute(size.X, size.Y, { left = 0, top = 0, right = 0, bottom = 0 }, partyCount, enemyCount, wanted)
	hud.compact = layout.compact
	hud.layout = layout
	-- P8d: text room. Shrink-to-fit labels may grow to the scaled size (Roblox doesn't scale those itself); chip
	-- widths are measured again (Roblox's text measuring follows the setting).
	local s = layout.textScale
	if s ~= hud.textScale then
		table.clear(chipWidths)
	end
	hud.textScale = s
	hud.chipHeight = math.floor(BattleHud.ChipHeight * s)
	for constraint, largest in hud.textSizes do
		constraint.MaxTextSize = math.floor(largest * s)
	end
	hud.inspectTitle.Size = UDim2.new(1, 0, 0, math.floor(20 * s))
	hud.inspectHeader.Position = UDim2.fromOffset(0, math.floor(20 * s))
	hud.inspectHeader.Size = UDim2.new(1, 0, 0, math.floor(18 * s))
	hud.inspectBody.Position = UDim2.fromOffset(0, math.floor(40 * s))
	hud.inspectBody.Size = UDim2.new(1, 0, 1, -math.floor(40 * s))

	place(hud.topBar, layout.topBar)
	place(hud.hint, layout.hint)
	place(hud.inspect, layout.inspect)
	place(hud.logToggle, layout.logToggle) -- P8c
	place(hud.logPanel, layout.logPanel)
	place(hud.pass, layout.pass)
	place(hud.deck, layout.deck) -- P15
	place(hud.discard, layout.discard)
	place(hud.wand, layout.wand) -- P17
	hud.dense = layout.dense
	local view = layout.battleView
	place(hud.log, { x = view.x + view.w * 0.3, y = view.y, w = view.w * 0.4, h = math.min(view.h, 96) })
	-- A batch 7: the callout sits over the arena, a little above the middle (anchored at its centre).
	local calloutW = math.min(view.w * 0.8, 380 * s)
	hud.callout.Position = UDim2.fromOffset(view.x + view.w / 2, view.y + view.h * 0.36)
	hud.callout.Size = UDim2.fromOffset(calloutW, math.floor(42 * s))
	local function rows(list: { RowUi }, rects: { HudLayout.Rect }, prefix: string)
		while #list < #rects do
			table.insert(list, makeRow(hud, hud.root))
		end
		for index, row in list do
			local rect = rects[index]
			row.button.Name = `{prefix}{index}`
			row.button.Visible = rect ~= nil
			if rect then
				place(row.button, rect)
				layoutRow(row, s, hud.chipHeight, layout.dense)
			end
		end
	end
	rows(hud.party, layout.partyRows, "PartyRow")
	rows(hud.enemies, layout.enemyRows, "EnemyRow")
end

local function makeChip(parent: Instance): ChipUi
	local frame: Frame = make("Frame", {
		Parent = parent,
		BackgroundColor3 = color("SlateLight"),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(40, BattleHud.ChipHeight),
	}, { corner(4) })
	local bar: Frame = make("Frame", {
		Parent = frame,
		Size = UDim2.new(0, 3, 1, 0),
		BorderSizePixel = 0,
	})
	local text: TextLabel = label({
		Parent = frame,
		Position = UDim2.fromOffset(7, 0),
		Size = UDim2.new(1, -11, 1, 0),
		TextSize = 14,
		TextColor3 = color("Parchment"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local icon: ImageLabel = make("ImageLabel", {
		Parent = frame,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(BattleHud.ChipHeight, BattleHud.ChipHeight),
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	})
	-- Badges over the icon's corners, outlined to read on it: stacks at the bottom right, rounds at the top right.
	local function badge(anchor: Vector2, position: UDim2, tint: string): TextLabel
		return label({
			Parent = icon,
			AnchorPoint = anchor,
			Position = position,
			Size = UDim2.fromScale(0.62, 0.62),
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextWrapped = false,
			TextColor3 = color(tint),
			TextStrokeTransparency = 0.15,
			TextStrokeColor3 = color("Night"),
			ZIndex = 2,
		})
	end
	local count = badge(Vector2.new(1, 1), UDim2.fromScale(1.1, 1.12), "Parchment")
	count.TextXAlignment = Enum.TextXAlignment.Right
	local rounds = badge(Vector2.new(1, 0), UDim2.fromScale(1.1, -0.12), "Gold")
	rounds.TextXAlignment = Enum.TextXAlignment.Right
	frame.Name, bar.Name, text.Name, icon.Name = "Chip", "Bar", "Text", "Icon"
	count.Name, rounds.Name = "Count", "Rounds"
	return { frame = frame, bar = bar, text = text, icon = icon, count = count, rounds = rounds }
end

-- P8b: the row's chips that fit, then "+N" for the rest (their words are in the details panel).
local function drawChips(row: RowUi, chips: { StatusChips.Chip })
	local width = row.status.AbsoluteSize.X
	if width < 1 then
		width = HudLayout.Rules.MinPanelWidth - 16
	end
	local gap = BattleHud.ChipGap
	-- Narrow rows (phones) use the shorter words.
	local narrow = width < BattleHud.ShortChipsBelow
	local list = chips
	if narrow then
		list = {}
		for _, chip in chips do
			local copy = table.clone(chip)
			copy.text = chip.short
			table.insert(list, copy)
		end
	end
	-- A batch 6: a chip with an icon is that much wider: the icon (a square as tall as the chip, then 2 px) takes the
	-- place of the color bar and its 7 px.
	local height = row.status.AbsoluteSize.Y
	if height < 1 then
		height = BattleHud.ChipHeight
	end
	local iconExtra = height + 2 - 7
	local icons: { [string]: StatusIcons.Icon } = {}
	for _, chip in list do
		local icon = if chip.icon then StatusIcons.get(chip.icon) else nil
		if icon then
			icons[chip.text] = icon
		end
	end
	local function measure(text: string): number
		return chipWidth(text) + (if icons[text] then iconExtra else 0)
	end
	local shown, hidden = StatusChips.fit(list, width, measure, gap)
	type Item = { text: string, color: string, icon: StatusIcons.Icon?, count: number?, rounds: number? }
	local items: { Item } = {}
	for _, chip in shown do
		table.insert(
			items,
			{ text = chip.text, color = chip.color, icon = icons[chip.text], count = chip.count, rounds = chip.rounds }
		)
	end
	if hidden > 0 then
		table.insert(items, { text = `+{hidden}`, color = "Mist" })
	end
	while #row.chips < #items do
		table.insert(row.chips, makeChip(row.status))
	end
	local x = 0
	for index, ui in row.chips do
		local item = items[index]
		ui.frame.Visible = item ~= nil
		if item then
			local w = measure(item.text)
			-- A long first chip (a telegraph) gives way to the "+N" chip after it.
			if index == 1 and hidden > 0 and #items == 2 then
				w = math.min(w, width - gap - measure(items[2].text))
			end
			w = math.max(0, math.min(w, width - x))
			ui.frame.Position = UDim2.fromOffset(x, 0)
			ui.frame.Size = UDim2.new(0, w, 1, 0)
			ui.bar.BackgroundColor3 = color(item.color)
			ui.text.Text = item.text
			local icon = item.icon
			ui.icon.Visible = icon ~= nil
			ui.bar.Visible = icon == nil
			if icon then
				ui.icon.Image = icon.image
				ui.icon.ImageRectOffset = Vector2.new(icon.x, icon.y)
				ui.icon.ImageRectSize = Vector2.new(icon.size, icon.size)
				ui.icon.Size = UDim2.fromOffset(height, height)
				ui.count.Text = if item.count then `×{item.count}` else ""
				ui.rounds.Text = if item.rounds then `{item.rounds}` else ""
				ui.text.Position = UDim2.fromOffset(height + 2, 0)
				ui.text.Size = UDim2.new(1, -(height + 6), 1, 0)
			else
				ui.text.Position = UDim2.fromOffset(7, 0)
				ui.text.Size = UDim2.new(1, -11, 1, 0)
			end
			x += w + gap
		end
	end
end

local function drawRow(hud: Hud, row: RowUi, data: any)
	hud.rowIds[row.button] = data.id
	-- P8d: a valid target says so in words too ("»"), not only with the gold outline. P10l: "»" (was "▸", which
	-- iPhones drew as an empty box: their fallback font has no geometric shapes; Latin-1 is in every font).
	row.name.Text = (if data.targetable then "» " else "")
		.. data.name
		.. (if data.ready then "  ✓" else "")
		.. (if data.connected then "" else "  (away)")
		.. (if data.isEnemy or hud.dense then "" else `  ·  Energy {data.energy}`) -- P8b: energy moved up from the status line
	local effects = #data.chips
	row.tag.Text = if not data.isEnemy
		then `Energy {data.energy}`
		elseif effects > 0 then `{effects} effect{if effects == 1 then "" else "s"}`
		else ""
	row.health.Text = data.healthText
	row.fill.Size = UDim2.fromScale(data.healthFraction, 1)
	row.fill.BackgroundColor3 = color(if data.healthFraction < 0.3 then "HealthLow" else "Health")
	if not hud.dense then
		drawChips(row, data.chips)
	end
	row.stroke.Enabled = data.targetable
	row.button.BackgroundTransparency = backdrop(if data.defeated then 0.6 else 0.1) -- P8d
	row.button.Active = data.targetable
end

function BattleHud.render(hud: Hud, view: View)
	hud.gui.Enabled = view.visible
	if not view.visible then
		return
	end
	relayout(hud, math.max(1, #view.party), math.max(1, #view.enemies))

	-- P8d: panels follow the player's Background Transparency setting.
	hud.topBar.BackgroundTransparency = backdrop(0.15)
	hud.inspect.BackgroundTransparency = backdrop(0.08)
	hud.logPanel.BackgroundTransparency = backdrop(0.05)
	hud.banner.BackgroundTransparency = backdrop(0.05)
	local timer = if view.secondsLeft then `  ·  {view.secondsLeft}s` else ""
	hud.topBar.Text = `{view.roundText}  ·  {view.phaseText}{timer}  ·  Log {if view.logOpen then "×" else "+"}` -- P8c; P10l: + and × (iPhones drew ▾ ▴ as boxes)
	hud.topBar.TextColor3 = color(if view.urgency == "Normal" then "Parchment" else "Gold")
	local motion = motionAllowed()
	hud.topBar.TextTransparency = if motion and view.urgency == "Critical" and os.clock() % 1 < 0.5 then 0.35 else 0
	hud.hint.Text = view.hint
	hud.log.Text = table.concat(view.log, "\n")

	table.clear(hud.rowIds)
	for index, row in hud.party do
		if view.party[index] then
			drawRow(hud, row, view.party[index])
		end
	end
	for index, row in hud.enemies do
		if view.enemies[index] then
			row.name.TextColor3 = color("EnemyLight") -- P8d: readable on the row (4.5:1)
			drawRow(hud, row, view.enemies[index])
		end
	end

	-- P8f: the hand. Resting cards fan gently; the picked one rises with a school glow; the zoomed one (hovered, else
	-- picked) grows in place (P8a2) and the hint moves up above it; an inspected one shows its details beside it
	-- (phones: above the hand). While spells play out the hand sinks out of the way. Cards ease to where they belong
	-- (snap with reduced motion); a card new in its slot rises from below.
	local layout = hud.layout
	local nowClock = os.clock()
	local dt = math.min(0.1, nowClock - hud.lastDraw)
	hud.lastDraw = nowClock
	local ease = if motion then 1 - math.exp(-BattleHud.EaseRate * dt) else 1
	local inspected: any = nil
	if layout then
		local hint = layout.hint
		local count = #view.cards
		local middle = (count + 1) / 2
		for index, ui in hud.cards do
			local card = view.cards[index]
			local rect = layout.cards[index]
			local spell = if card then SpellConfig.get(card.spellId) else nil
			ui.button.Visible = spell ~= nil and rect ~= nil
			hud.cardIds[index] = if card then card.cardId else nil :: any
			if not (card and spell and rect) then
				ui.cardId, ui.shown = nil, nil
				continue
			end
			local zoom = if card.zoomed then HudLayout.zoomRect(layout, index) else nil
			local box = zoom or rect
			local mode: SpellCard.Mode = if layout.compact and not zoom then "Compact" else "Standard"
			SpellCard.draw(ui.card, spell, box.w, box.h, mode, {
				affordable = card.playable,
				dimmed = view.cardsLocked,
				selected = card.selected,
				cost = card.cost,
				reaction = card.reaction, -- P10p
			})
			ui.button.ZIndex = if zoom then 2 else 1 -- over the other cards and the hint; under the log and details
			-- Where it belongs: its bottom middle, turn and size.
			local step = index - middle
			local x = box.x + box.w / 2
			local y = box.y + box.h
			local rot = 0
			if not zoom then
				rot = step * BattleHud.FanDegrees
				y += (step * step - (middle - 1) ^ 2) * BattleHud.FanDrop -- outer cards on the hand's line, middle up
				if card.selected then
					y -= BattleHud.SelectedLift
					rot = 0
				end
			end
			if view.handLowered then
				y += rect.h * BattleHud.LoweredShare
			end
			if card.shaking and motion then
				x += math.sin(nowClock * 60) * 6
			end
			-- Ease toward it. Growing or shrinking eases through UIScale from the old size, so the card is laid
			-- out once per size.
			local size = Vector2.new(box.w, box.h)
			local shown = if ui.cardId == card.cardId and ui.shown
				then ui.shown
				else { x = x, y = y + (if motion then rect.h else 0), rot = rot, scale = 1 }
			if ui.size and ui.size ~= size then
				shown.scale *= ui.size.X / size.X
			end
			ui.cardId, ui.size, ui.shown = card.cardId, size, shown
			shown.x += (x - shown.x) * ease
			shown.y += (y - shown.y) * ease
			shown.rot += (rot - shown.rot) * ease
			shown.scale += (1 - shown.scale) * ease
			ui.button.Position = UDim2.fromOffset(math.floor(shown.x + 0.5), math.floor(shown.y + 0.5))
			ui.button.Size = UDim2.fromOffset(box.w, box.h)
			ui.button.Rotation = shown.rot
			ui.scale.Scale = shown.scale
			if zoom and zoom.y < hint.y + hint.h and zoom.x < hint.x + hint.w and hint.x < zoom.x + zoom.w then
				local gap = if layout.compact then 6 else 10
				hint = {
					x = hint.x,
					y = math.max(layout.zoomLane.y, zoom.y - gap - hint.h),
					w = hint.w,
					h = hint.h,
				}
			end
			if card.inspected and not view.handLowered then
				inspected = { spell = spell, zoom = zoom or rect, live = card.reaction and card.reaction.lines }
			end
		end
		place(hud.hint, hint)
	end
	-- P8f: the inspected card's details: phones in the details area above the hand; bigger screens beside the grown
	-- card within the lane between the side panels, else above it.
	if layout and inspected then
		local zoom, lane, gap = inspected.zoom, layout.zoomLane, 10
		local x, y, w, h
		if layout.compact then
			x, y, w, h = layout.inspect.x, layout.inspect.y, layout.inspect.w, layout.inspect.h
		else
			local maxW = HudLayout.Rules.InspectMaxWidth
			local rightRoom = lane.x + lane.w - (zoom.x + zoom.w + gap)
			local leftRoom = zoom.x - gap - lane.x
			h = zoom.h
			y = zoom.y
			if rightRoom >= 240 then
				w = math.min(maxW, rightRoom)
				x = zoom.x + zoom.w + gap
			elseif leftRoom >= 240 then
				w = math.min(maxW, leftRoom)
				x = zoom.x - gap - w
			else
				w = math.min(maxW, lane.w)
				h = math.min(220, zoom.y - gap - lane.y)
				x, y = lane.x + (lane.w - w) / 2, zoom.y - gap - h
			end
		end
		hud.cardDetails.frame.ZIndex = 3
		SpellCard.drawDetails(hud.cardDetails, inspected.spell, x, y, w, h, view.initiative, inspected.live)
	else
		hud.cardDetails.frame.Visible = false
	end

	-- P8b: fighter details.
	local inspect = view.inspect
	-- Phones: only while held, since there it covers the rows and figures a selected card needs as targets.
	hud.inspect.Visible = inspect ~= nil and view.banner == nil and (view.inspectHeld or not hud.compact)
	if inspect then
		local school = Palette.Schools[inspect.school]
		hud.inspectTitle.Text = inspect.title
		hud.inspectTitle.TextColor3 = color(inspect.titleColor or (if school then school.glow else "Gold"))
		hud.inspectHeader.Text = inspect.header
		local body = table.clone(inspect.lines)
		for _, line in inspect.teamUps do
			table.insert(body, line)
		end
		hud.inspectBody.Text = table.concat(body, "\n")
	end

	hud.pass.Active = view.passEnabled
	hud.pass.BackgroundTransparency = if view.passEnabled then 0 else 0.5

	-- P15: finite decks: the counter (red when nothing is left to draw), and Discard while a card is picked.
	local deck = view.deck
	hud.deck.Visible = deck ~= nil and view.banner == nil and not (hud.compact and view.discardEnabled) -- P17
	if deck then
		hud.deck.Text = if hud.compact -- P17: phones: a small square with what's left to draw
			then deck.short
			elseif deck.warning == "Out" then "Out of spells"
			else deck.text
		hud.deck.TextColor3 = color(if deck.warning == "None" then "Parchment" else "Gold")
		hud.deck.BackgroundColor3 = if deck.warning == "Out" or deck.warning == "Empty"
			then Color3.fromRGB(120, 30, 40)
			else color("Night")
	end
	hud.discard.Visible = view.discardEnabled
	-- P17: the wand, beside the deck counter; Discard takes its place while a card is picked.
	local wand = view.wand
	hud.wand.Visible = wand ~= nil and view.banner == nil and not view.discardEnabled
	if wand then
		hud.wand.Active = wand.enabled
		hud.wand.TextTransparency = if wand.enabled then 0 else 0.5
		hud.wand.BackgroundColor3 = color(if wand.selected then "Arcane" else "Night")
		hud.wand.TextColor3 = color(if wand.selected then "Night" else "Parchment")
		local stroke = hud.wand:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Enabled = wand.selected
		end
	end

	-- P8c: the full log, kept scrolled to the newest line as lines arrive.
	hud.logPanel.Visible = view.logOpen
	if view.logOpen then
		if #view.history ~= hud.logCount then
			hud.logCount = #view.history
			hud.logText.Text = if #view.history > 0 then table.concat(view.history, "\n") else "Nothing yet."
			task.defer(function()
				hud.logScroll.CanvasPosition = Vector2.new(0, math.max(0, hud.logScroll.AbsoluteCanvasSize.Y))
			end)
		end
	else
		hud.logCount = -1
	end

	-- A batch 7: the callout pops in, holds, then fades (stays put with reduce motion: no pop).
	local callout = view.callout
	hud.callout.Visible = callout ~= nil and view.banner == nil
	if callout then
		local first = color(callout.colors[1] or "Gold")
		local second = color(callout.colors[2] or callout.colors[1] or "Gold")
		hud.calloutText.Text = callout.text
		hud.calloutText.TextColor3 = if callout.style == "Boss"
			then color("Gold")
			elseif callout.style == "Enemy" then color("EnemyLight") -- P10p
			else color("Parchment")
		hud.calloutGradient.Color = ColorSequence.new(first, second)
		local p = callout.progress
		local fade = math.clamp((p - 0.8) / 0.2, 0, 1)
		hud.calloutScale.Scale = 0.85 + 0.15 * math.min(1, p / 0.1) ^ 0.5
		hud.callout.BackgroundTransparency = 0.2 + 0.8 * fade
		hud.calloutStroke.Transparency = fade
		hud.calloutText.TextTransparency = fade
		hud.calloutText.TextStrokeTransparency = 0.4 + 0.6 * fade
	end

	local banner = view.banner
	hud.banner.Visible = banner ~= nil
	if banner then
		hud.bannerText.Text = if banner.outcome == "Victory" then "Victory!" else "Defeat"
		-- P8c: the numbers, and room for them: 18 px a line between the title and the buttons.
		local lines = #banner.summary
		hud.summary.Text = table.concat(banner.summary, "\n")
		hud.summary.Size = UDim2.new(1, -24, 0, lines * 18)
		local buttonsY = 74 + lines * 18 + 8
		hud.rematch.Position = UDim2.new(0.5, -76, 0, buttonsY)
		hud.leave.Position = UDim2.new(0.5, 76, 0, buttonsY)
		hud.banner.Size = UDim2.fromOffset(math.min(420, hud.root.AbsoluteSize.X - 16), buttonsY + 52 + 12)
		hud.rematch.Text = banner.rematchText
		hud.rematch.Active = banner.rematchEnabled
		hud.rematch.BackgroundTransparency = if banner.rematchEnabled then 0 else 0.5
		hud.leave.Active = banner.leaveEnabled
		hud.leave.BackgroundTransparency = if banner.leaveEnabled then 0 else 0.5
	end
end

-- P8e: shows the battle camera setting on its button.
function BattleHud.setCameraMode(hud: Hud, mode: string)
	hud.cameraButton.Text = `Camera: {mode}`
end

function BattleHud.destroy(hud: Hud)
	hud.gui:Destroy()
end

return table.freeze(BattleHud)
