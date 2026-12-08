--!strict
-- Battle HUD drawing (U10). Owner: U. Turns a BattleState view into GUI objects, laid out by HudLayout and
-- colored by the A00 palette. Holds no game logic: taps go straight to the handlers.
-- Built once, then updated in place every frame; re-laid out when the screen size or party size changes.

local GuiService = game:GetService("GuiService")

local HudLayout = require("./HudLayout")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")

type View = any -- BattleState.View (kept loose to avoid a require cycle through types)

export type Handlers = {
	onCard: (cardId: string) -> (),
	onHover: ((cardId: string?) -> ())?, -- P8a: desktop: the mouse entered (id) or left (nil) a card
	onHold: ((cardId: string?) -> ())?, -- P8a: a card was held down (id) or let go (nil)
	onTarget: (participantId: string) -> (),
	onPass: () -> (),
	onRematch: () -> (),
	onLeave: () -> (),
}

type RowUi =
	{ button: TextButton, name: TextLabel, fill: Frame, health: TextLabel, status: TextLabel, stroke: UIStroke }
type CardUi = {
	button: TextButton,
	name: TextLabel,
	cost: TextLabel,
	text: TextLabel,
	stripe: Frame,
	stroke: UIStroke,
	press: {}?, -- P8a: the current press, until it ends
	held: boolean, -- P8a: that press became a hold: its tap doesn't select
}

export type Hud = {
	gui: ScreenGui,
	root: Frame,
	handlers: Handlers,
	topBar: TextLabel,
	hint: TextLabel,
	log: TextLabel,
	inspect: Frame, -- P8a: card details panel
	inspectTitle: TextLabel,
	inspectHeader: TextLabel,
	inspectBody: TextLabel,
	pass: TextButton,
	banner: Frame,
	bannerText: TextLabel,
	rematch: TextButton,
	leave: TextButton,
	party: { RowUi },
	enemies: { RowUi },
	cards: { CardUi },
	cardIds: { string },
	rowIds: { [TextButton]: string },
	layoutKey: string,
	layout: HudLayout.Layout?,
	compact: boolean,
}

local BattleHud = {}

BattleHud.HoldSeconds = 0.35 -- P8a: a press this long inspects a card instead of choosing it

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
	local status = label({
		Parent = button,
		Position = UDim2.new(0, 8, 1, -18),
		Size = UDim2.new(1, -16, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color("Mist"),
		TextSize = 14,
	})
	button.Activated:Connect(function()
		local id = hud.rowIds[button]
		if id then
			hud.handlers.onTarget(id)
		end
	end)
	-- Names make the HUD readable in the Explorer and reachable by automated playtests.
	name.Name, bar.Name, fill.Name, health.Name, status.Name = "Name", "HealthBar", "HealthFill", "Health", "Status"
	return { button = button, name = name, fill = fill, health = health, status = status, stroke = stroke }
end

local function makeCard(hud: Hud, index: number): CardUi
	local button: TextButton = make("TextButton", {
		Parent = hud.root,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = color("Parchment"),
	}, { corner(10) })
	local stroke: UIStroke = make("UIStroke", {
		Parent = button,
		Thickness = 3,
		Color = color("Gold"),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Enabled = false,
	})
	local stripe = make("Frame", {
		Parent = button,
		Size = UDim2.new(1, 0, 0, 8),
		BorderSizePixel = 0,
	}, { corner(10) })
	local cost = label({
		Parent = button,
		Position = UDim2.new(1, -30, 0, 10),
		Size = UDim2.fromOffset(24, 24),
		BackgroundTransparency = 0,
		BackgroundColor3 = color("Gold"),
		TextColor3 = color("Night"),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
	})
	corner(12).Parent = cost
	local name = label({
		Parent = button,
		Position = UDim2.fromOffset(6, 12),
		Size = UDim2.new(1, -38, 0.3, 0),
		TextColor3 = color("Night"),
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = 14,
	})
	local text = label({
		Parent = button,
		Position = UDim2.new(0, 6, 0.42, 0),
		Size = UDim2.new(1, -12, 0.56, 0),
		TextColor3 = color("Slate"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = 12, -- card detail text, shown on bigger screens only
	})
	local ui: CardUi
	button.Activated:Connect(function()
		if ui.held then -- P8a: a hold only inspects
			ui.held = false
			return
		end
		local id = hud.cardIds[index]
		if id then
			hud.handlers.onCard(id)
		end
	end)
	-- P8a: touch: press and hold shows the card's details until let go (a mouse has hover).
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local press = {}
		ui.press, ui.held = press, false
		task.delay(BattleHud.HoldSeconds, function()
			local onHold, id = hud.handlers.onHold, hud.cardIds[index]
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
		local onHold = hud.handlers.onHold
		if ui.held and onHold then
			onHold(nil)
		end
	end)
	-- P8a: desktop hover shows the card's details; touch uses the selection instead.
	button.MouseEnter:Connect(function()
		local onHover = hud.handlers.onHover
		if onHover and hud.cardIds[index] then
			onHover(hud.cardIds[index])
		end
	end)
	button.MouseLeave:Connect(function()
		local onHover = hud.handlers.onHover
		if onHover then
			onHover(nil)
		end
	end)
	button.Name = `Card{index}`
	name.Name, cost.Name, text.Name, stripe.Name = "Name", "Cost", "Description", "Stripe"
	ui = {
		button = button,
		name = name,
		cost = cost,
		text = text,
		stripe = stripe,
		stroke = stroke,
		press = nil,
		held = false,
	}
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
		rowIds = {},
		layoutKey = "",
		layout = nil,
		compact = false,
	}
	corner(6).Parent = hud.topBar
	-- The hint sits between the side panels, which is narrow on phones: long hints shrink down to 14 px, never below.
	hud.hint.TextScaled = true
	make("UITextSizeConstraint", { Parent = hud.hint, MinTextSize = HudLayout.Rules.MinTextSize, MaxTextSize = 16 })
	root.Name = "Root"
	hud.topBar.Name, hud.hint.Name, hud.log.Name = "TopBar", "Hint", "Log"
	hud.pass.Name, hud.banner.Name = "PassButton", "Banner"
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

	-- P8a: the details panel: name, "School · cost · targets", then one line per effect and team-up.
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
	make(
		"UITextSizeConstraint",
		{ Parent = hud.inspectBody, MinTextSize = HudLayout.Rules.MinTextSize, MaxTextSize = 15 }
	)
	hud.inspect.Name, hud.inspectTitle.Name = "Inspect", "InspectTitle"
	hud.inspectHeader.Name, hud.inspectBody.Name = "InspectHeader", "InspectBody"
	hud.bannerText.Name, hud.rematch.Name = "BannerText", "RematchButton"
	hud.leave.Name = "LeaveButton"

	hud.pass.Activated:Connect(function()
		handlers.onPass()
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

	gui.Parent = playerGui
	return hud
end

local function relayout(hud: Hud, partyCount: number, enemyCount: number)
	local size = hud.root.AbsoluteSize
	local key = `{size.X}x{size.Y}:{partyCount}:{enemyCount}`
	if key == hud.layoutKey or size.X < 1 then
		return
	end
	hud.layoutKey = key
	local layout =
		HudLayout.compute(size.X, size.Y, { left = 0, top = 0, right = 0, bottom = 0 }, partyCount, enemyCount)
	hud.compact = layout.compact
	hud.layout = layout

	place(hud.topBar, layout.topBar)
	place(hud.hint, layout.hint)
	place(hud.inspect, layout.inspect)
	place(hud.pass, layout.pass)
	local view = layout.battleView
	place(hud.log, { x = view.x + view.w * 0.3, y = view.y, w = view.w * 0.4, h = math.min(view.h, 96) })
	for index, card in hud.cards do
		place(card.button, layout.cards[index])
		-- Phones: the name goes under the cost badge and gets the full card width; detail text is hidden there.
		if layout.compact then
			card.name.Position = UDim2.fromOffset(6, 36)
			card.name.Size = UDim2.new(1, -12, 1, -40)
		else
			card.name.Position = UDim2.fromOffset(6, 12)
			card.name.Size = UDim2.new(1, -38, 0.3, 0)
		end
	end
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
			end
		end
	end
	rows(hud.party, layout.partyRows, "PartyRow")
	rows(hud.enemies, layout.enemyRows, "EnemyRow")
end

local function drawRow(hud: Hud, row: RowUi, data: any)
	hud.rowIds[row.button] = data.id
	row.name.Text = data.name .. (if data.ready then "  ✓" else "") .. (if data.connected then "" else "  (away)")
	row.health.Text = data.healthText
	row.fill.Size = UDim2.fromScale(data.healthFraction, 1)
	row.fill.BackgroundColor3 = color(if data.healthFraction < 0.3 then "HealthLow" else "Health")
	local parts = { `Energy {data.energy}` }
	if data.shield > 0 then
		table.insert(parts, `Shield {data.shield}`)
	end
	if data.burnTurns > 0 then
		table.insert(parts, `Burning ({data.burnTurns})`)
	end
	if data.taunting then
		table.insert(parts, "Taunting") -- G37
	end
	if data.reflect and data.reflect > 0 then
		table.insert(parts, `Reflect {data.reflect}`) -- G38
	end
	if data.regenTurns and data.regenTurns > 0 then
		table.insert(parts, `Regen ({data.regenTurns})`) -- G41
	end
	if data.bondTurns and data.bondTurns > 0 then
		table.insert(parts, `Bonded ({data.bondTurns})`) -- P5
	end
	if data.vitality and data.vitality > 0 then
		table.insert(parts, `Vitality {data.vitality}`) -- P5
	end
	if data.momentum and data.momentum > 0 then
		table.insert(parts, `Momentum {data.momentum}`) -- P6
	end
	if data.ward then
		table.insert(parts, data.ward) -- P6
	end
	if data.frozen then
		table.insert(parts, "Frozen")
	end
	if data.charm and data.charm > 0 then
		table.insert(parts, `Next spell +{data.charm}%`)
	end
	if data.weakness and data.weakness > 0 then
		table.insert(parts, `Next spell -{data.weakness}%`)
	end
	if data.mark and data.mark > 0 then
		table.insert(parts, `Marked +{data.mark}%`)
	end
	if data.guard and data.guard > 0 then
		table.insert(parts, `Guarding -{data.guard}%`) -- P9
	end
	if data.vulnerable and data.vulnerable > 0 then
		table.insert(parts, `Vulnerable +{data.vulnerable}%`) -- P9
	end
	if data.storm then
		table.insert(parts, `Storm {data.storm}`) -- P9
	end
	if data.tempo then
		table.insert(parts, data.tempo) -- G42
	end
	if data.weakTo then
		table.insert(parts, `Weak to {data.weakTo}`)
	end
	if data.intent then
		table.insert(parts, 1, (if data.intentDanger then "⚠ " else "") .. data.intent) -- P9: telegraph first
	end
	row.status.Text = table.concat(parts, "  ·  ")
	row.stroke.Enabled = data.targetable
	row.button.BackgroundTransparency = if data.defeated then 0.6 else 0.1
	row.button.Active = data.targetable
end

function BattleHud.render(hud: Hud, view: View)
	hud.gui.Enabled = view.visible
	if not view.visible then
		return
	end
	relayout(hud, math.max(1, #view.party), math.max(1, #view.enemies))

	local timer = if view.secondsLeft then `  ·  {view.secondsLeft}s` else ""
	hud.topBar.Text = `{view.roundText}  ·  {view.phaseText}{timer}`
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
			row.name.TextColor3 = color("Enemy")
			drawRow(hud, row, view.enemies[index])
		end
	end

	for index, ui in hud.cards do
		local card = view.cards[index]
		ui.button.Visible = card ~= nil
		hud.cardIds[index] = if card then card.cardId else nil :: any
		if card then
			local school = Palette.Schools[card.school]
			ui.stripe.BackgroundColor3 = color(if school then school.main else "Mist")
			ui.name.Text = card.name
			ui.cost.Text = tostring(card.cost)
			ui.text.Text = card.description
			ui.text.Visible = not hud.compact -- phones: name and cost only, keeping all phone text 14 px or larger
			ui.stroke.Enabled = card.selected
			local dim = not card.playable or view.cardsLocked
			ui.button.BackgroundTransparency = if dim then 0.45 else 0
		end
	end
	-- Lift the selected card a little; shake a refused one (U22).
	local layout = hud.layout
	if layout then
		for index, ui in hud.cards do
			local card = view.cards[index]
			local rect = layout.cards[index]
			if rect then
				local shakeX = if card and card.shaking and motion then math.sin(os.clock() * 60) * 6 else 0
				ui.button.Position =
					UDim2.fromOffset(rect.x + shakeX, rect.y - (if card and card.selected then 12 else 0))
			end
		end
	end

	-- P8a: card details.
	local inspect = view.inspect
	-- Phones: only while held, since there it covers the rows and figures a selected card needs as targets.
	hud.inspect.Visible = inspect ~= nil and view.banner == nil and (view.inspectHeld or not hud.compact)
	if inspect then
		local school = Palette.Schools[inspect.school]
		hud.inspectTitle.Text = inspect.title
		hud.inspectTitle.TextColor3 = color(if school then school.glow else "Gold")
		hud.inspectHeader.Text = inspect.header
		local body = table.clone(inspect.lines)
		for _, line in inspect.teamUps do
			table.insert(body, line)
		end
		hud.inspectBody.Text = table.concat(body, "\n")
	end

	hud.pass.Active = view.passEnabled
	hud.pass.BackgroundTransparency = if view.passEnabled then 0 else 0.5

	local banner = view.banner
	hud.banner.Visible = banner ~= nil
	if banner then
		hud.bannerText.Text = if banner.outcome == "Victory" then "Victory!" else "Defeat"
		hud.rematch.Text = banner.rematchText
		hud.rematch.Active = banner.rematchEnabled
		hud.rematch.BackgroundTransparency = if banner.rematchEnabled then 0 else 0.5
		hud.leave.Active = banner.leaveEnabled
		hud.leave.BackgroundTransparency = if banner.leaveEnabled then 0 else 0.5
	end
end

function BattleHud.destroy(hud: Hud)
	hud.gui:Destroy()
end

return table.freeze(BattleHud)
