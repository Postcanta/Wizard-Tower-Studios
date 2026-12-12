--!strict
-- Progress screens (U20). Owner: U. Draws ProgressState: the level badge and quest tracker, reward and quest
-- messages, the school picker, the spellbook (deck and items), NPC dialogue and the quest log. Holds no rules: taps go to the handlers, which ask ProgressState what to send.
-- Rebuilt only when the state's version changes. Hidden while a battle is on screen.
-- Sizes: every tap target is at least 44 px; text is at least 14 px. Panels shrink with the screen (Scale sizes
-- with a max size), so the same layout works on phones and desktops.

local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SpellCard = require("./SpellCard")
local ProgressState = require("./ProgressState")

type State = ProgressState.State

export type Handlers = {
	onSend: (request: any) -> (),
	onChanged: () -> (), -- local-only change (tab, draft edit): redraw
}

export type Screens = {
	gui: ScreenGui,
	state: State,
	handlers: Handlers,
	badge: Frame,
	toastList: Frame,
	pickerBackdrop: Frame,
	spellbookBackdrop: Frame,
	dialogueBackdrop: Frame,
	questBackdrop: Frame,
	drawnVersion: number,
	toastCount: number,
	inspectSpellId: string?, -- P8f: the deck card whose details are open (tap a card; tap the details to close)
}

local ProgressScreens = {}

ProgressScreens.DeckCard = Vector2.new(124, 172) -- P8f: a deck card's size in the spellbook (px)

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

local function corner(radius: number): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, radius) })
end

local function text(props: { [string]: any }): TextLabel
	local base: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextColor3 = color("Parchment"),
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for key, value in props do
		base[key] = value
	end
	return make("TextLabel", base)
end

local function button(props: { [string]: any }, onTap: () -> ()): TextButton
	local base: { [string]: any } = {
		AutoButtonColor = true,
		BackgroundColor3 = color("Gold"),
		TextColor3 = color("Night"),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
	}
	for key, value in props do
		base[key] = value
	end
	local b: TextButton = make("TextButton", base, { corner(8) })
	b.Activated:Connect(onTap)
	return b
end

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if not child:IsA("UIComponent") then
			child:Destroy()
		end
	end
end

local function list(parent: Instance, direction: Enum.FillDirection?, padding: number?): UIListLayout
	return make("UIListLayout", {
		Parent = parent,
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, padding or 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

-- A dimmed full-screen layer that blocks taps behind it, with a centered panel.
local function modal(gui: ScreenGui, name: string, maxW: number, maxH: number): (Frame, Frame)
	local backdrop: Frame = make("TextButton", {
		Parent = gui,
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color("Night"),
		BackgroundTransparency = 0.35,
		Visible = false,
		ZIndex = 10,
	})
	local panel: Frame = make("Frame", {
		Parent = backdrop,
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.94, 0.94),
		BackgroundColor3 = color("Slate"),
		ZIndex = 11,
	}, { corner(12) })
	make("UISizeConstraint", { Parent = panel, MaxSize = Vector2.new(maxW, maxH) })
	make("UIPadding", {
		Parent = panel,
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
	})
	return backdrop, panel
end

function ProgressScreens.new(playerGui: Instance, state: State, handlers: Handlers): Screens
	local gui: ScreenGui = make("ScreenGui", {
		Name = "ArcaneProgress",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
	})

	-- Badge: level, XP bar, Glimmer, and the Spellbook / Choose school buttons. Top left, under the Roblox bar.
	local badge: Frame = make("Frame", {
		Parent = gui,
		Name = "Badge",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(220, 140),
		BackgroundTransparency = 1,
	})
	local card: Frame = make("Frame", {
		Parent = badge,
		Name = "Card",
		Size = UDim2.new(1, 0, 0, 60),
		BackgroundColor3 = color("Slate"),
		BackgroundTransparency = 0.1,
	}, { corner(8) })
	text({
		Parent = card,
		Name = "Level",
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(0.5, -10, 0, 20),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
	})
	text({
		Parent = card,
		Name = "Currency",
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.new(0.5, -10, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = color("Gold"),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
	})
	local bar: Frame = make("Frame", {
		Parent = card,
		Name = "XpBar",
		Position = UDim2.fromOffset(10, 27),
		Size = UDim2.new(1, -20, 0, 8),
		BackgroundColor3 = color("Night"),
	}, { corner(4) })
	make(
		"Frame",
		{ Parent = bar, Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = color("Gold") },
		{ corner(4) }
	)
	text({
		Parent = card,
		Name = "Xp",
		Position = UDim2.fromOffset(10, 38),
		Size = UDim2.new(1, -20, 0, 18),
		TextColor3 = color("Mist"),
	})
	local buttons: Frame = make("Frame", {
		Parent = badge,
		Name = "Buttons",
		Position = UDim2.fromOffset(0, 66),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
	})
	list(buttons, Enum.FillDirection.Horizontal, 6)
	local tracker = text({
		Parent = badge,
		Name = "Tracker",
		Position = UDim2.fromOffset(0, 116),
		Size = UDim2.fromOffset(300, 24),
		BackgroundTransparency = 0.25,
		BackgroundColor3 = color("Night"),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Visible = false,
	})
	corner(6).Parent = tracker
	make("UIPadding", { Parent = tracker, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })

	local toastList: Frame = make("Frame", {
		Parent = gui,
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.5, 0, 0, 140),
		BackgroundTransparency = 1,
	})
	make("UISizeConstraint", { Parent = toastList, MinSize = Vector2.new(260, 0), MaxSize = Vector2.new(460, 140) })
	list(toastList, nil, 6)

	local pickerBackdrop = modal(gui, "SchoolPicker", 760, 420)
	local spellbookBackdrop = modal(gui, "Spellbook", 720, 520)
	local dialogueBackdrop = modal(gui, "Dialogue", 680, 300)
	local questBackdrop = modal(gui, "QuestLog", 640, 440)

	gui.Parent = playerGui
	return {
		gui = gui,
		state = state,
		handlers = handlers,
		badge = badge,
		toastList = toastList,
		pickerBackdrop = pickerBackdrop,
		spellbookBackdrop = spellbookBackdrop,
		dialogueBackdrop = dialogueBackdrop,
		questBackdrop = questBackdrop,
		drawnVersion = -1,
		toastCount = -1,
	}
end

local function local_(screens: Screens, action: () -> ())
	action()
	screens.handlers.onChanged()
end

local function send(screens: Screens, request: any)
	if request then
		screens.handlers.onSend(request)
	end
end

local function drawBadge(screens: Screens)
	local state = screens.state
	local info = ProgressState.badge(state)
	screens.badge.Visible = info ~= nil
	if not info then
		return
	end
	local card = screens.badge:FindFirstChild("Card") :: Frame
	(card:FindFirstChild("Level") :: TextLabel).Text = info.level;
	(card:FindFirstChild("Currency") :: TextLabel).Text = info.currency;
	(card:FindFirstChild("Xp") :: TextLabel).Text = info.xpText;
	((card:FindFirstChild("XpBar") :: Frame):FindFirstChild("Fill") :: Frame).Size = UDim2.fromScale(info.xpFraction, 1)

	local buttons = screens.badge:FindFirstChild("Buttons") :: Frame
	clear(buttons)
	local spellbookButton = button({
		Parent = buttons,
		Name = "SpellbookButton",
		Text = "Spellbook",
		Size = UDim2.fromOffset(110, 44),
		LayoutOrder = 1,
	}, function()
		local_(screens, function()
			ProgressState.openSpellbook(state, nil)
		end)
	end)
	if ProgressState.hasNewSpells(state) then
		-- U21: a tag on the corner until the player has looked at their deck.
		text({
			Parent = spellbookButton,
			Name = "NewTag",
			Text = "NEW",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 6, 0, -8),
			Size = UDim2.fromOffset(40, 18),
			BackgroundTransparency = 0,
			BackgroundColor3 = color("Ember"),
			TextColor3 = color("Parchment"),
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = (spellbookButton.ZIndex or 1) + 1,
		})
	end
	if state.view and state.view.school ~= nil then
		button({
			Parent = buttons,
			Name = "QuestsButton",
			Text = "Quests",
			Size = UDim2.fromOffset(104, 44),
			LayoutOrder = 2,
			BackgroundColor3 = color("SlateLight"),
			TextColor3 = color("Parchment"),
		}, function()
			local_(screens, function()
				ProgressState.openQuestLog(state)
			end)
		end)
	elseif state.view then
		button({
			Parent = buttons,
			Name = "ChooseSchoolButton",
			Text = "Pick school",
			Size = UDim2.fromOffset(104, 44),
			LayoutOrder = 2,
			BackgroundColor3 = color("SlateLight"),
			TextColor3 = color("Parchment"),
		}, function()
			local_(screens, function()
				ProgressState.reopenPicker(state)
			end)
		end)
	end
	local tracker = screens.badge:FindFirstChild("Tracker") :: TextLabel
	local next_ = ProgressState.tracker(state)
	tracker.Visible = next_ ~= nil
	tracker.Text = next_ or ""
end

local function drawToasts(screens: Screens, now: number)
	local toasts = ProgressState.toasts(screens.state, now)
	clear(screens.toastList)
	for index, toast in toasts do
		local tint = if toast.kind == "Problem"
			then "HealthLow"
			elseif toast.kind == "LevelUp" then "Gold"
			elseif toast.kind == "Quest" then "SlateLight"
			else "Slate"
		local box: Frame = make("Frame", {
			Parent = screens.toastList,
			Name = `Toast{index}`,
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 0, 22 * #toast.lines + 14),
			BackgroundColor3 = color(tint),
			BackgroundTransparency = if toast.kind == "Reward" then 0.1 else 0,
		}, { corner(8) })
		text({
			Parent = box,
			Name = "Text",
			Position = UDim2.fromOffset(10, 7),
			Size = UDim2.new(1, -20, 1, -14),
			Text = table.concat(toast.lines, "\n"),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = color(if toast.kind == "LevelUp" then "Night" else "Parchment"),
			Font = Enum.Font.GothamBold,
			TextSize = 15,
		})
	end
end

local function drawPicker(screens: Screens)
	local state = screens.state
	local backdrop = screens.pickerBackdrop
	backdrop.Visible = state.picker.open
	local panel = backdrop:FindFirstChild("Panel") :: Frame
	clear(panel)
	if not state.picker.open then
		return
	end
	text({
		Parent = panel,
		Name = "Title",
		Size = UDim2.new(1, 0, 0, 26),
		Text = "Choose your school",
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		ZIndex = 12,
	})
	text({
		Parent = panel,
		Name = "Subtitle",
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "Your school decides your first spells. You can't change it later.",
		TextColor3 = color("Mist"),
		ZIndex = 12,
	})
	local row: Frame = make("Frame", {
		Parent = panel,
		Name = "Schools",
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 1, -104),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})
	list(row, Enum.FillDirection.Horizontal, 8)
	local schools = SchoolConfig.Ids -- P4: as many cards as there are schools
	for index, school in schools do
		local chosen = state.picker.choice == school
		local schoolCard: TextButton = make("TextButton", {
			Parent = row,
			Name = school,
			LayoutOrder = index,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.new(1 / #schools, -6, 1, 0),
			BackgroundColor3 = color(if chosen then "SlateLight" else "Night"),
			ZIndex = 12,
		}, { corner(10) })
		make("UIStroke", {
			Parent = schoolCard,
			Thickness = 3,
			Color = color("Gold"),
			Enabled = chosen,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		})
		make("Frame", {
			Parent = schoolCard,
			Name = "Stripe",
			Size = UDim2.new(1, 0, 0, 8),
			BackgroundColor3 = color(school),
			ZIndex = 13,
		}, { corner(10) })
		text({
			Parent = schoolCard,
			Name = "Name",
			Position = UDim2.fromOffset(10, 12),
			Size = UDim2.new(1, -20, 0, 24),
			Text = SchoolConfig.ById[school].displayName,
			Font = Enum.Font.GothamBold,
			TextSize = 20,
			TextColor3 = color(Palette.Schools[school].glow),
			ZIndex = 13,
		})
		local blurb = text({
			Parent = schoolCard,
			Name = "Blurb",
			Position = UDim2.fromOffset(10, 38),
			Size = UDim2.new(1, -20, 1, -44),
			Text = `{ProgressState.SchoolBlurbs[school]}\n\nSooner for you: {table.concat(
				ProgressState.schoolSpells(school),
				", "
			)}`,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextScaled = true,
			ZIndex = 13,
		})
		make("UITextSizeConstraint", { Parent = blurb, MinTextSize = 14, MaxTextSize = 16 })
		schoolCard.Activated:Connect(function()
			local_(screens, function()
				ProgressState.chooseSchoolCard(state, school)
			end)
		end)
	end
	local footer: Frame = make("Frame", {
		Parent = panel,
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})
	button({
		Parent = footer,
		Name = "LaterButton",
		Text = "Decide later",
		Size = UDim2.fromOffset(140, 44),
		BackgroundColor3 = color("SlateLight"),
		TextColor3 = color("Parchment"),
		ZIndex = 13,
	}, function()
		local_(screens, function()
			ProgressState.decideLater(state)
		end)
	end)
	local choice = state.picker.choice
	local waiting = ProgressState.choosingSchool(state, os.clock()) -- P10j: sent; waiting for the server
	local confirm = button({
		Parent = footer,
		Name = "ConfirmButton",
		Text = if waiting
			then "Joining..."
			elseif choice then `Become {ProgressState.wizardOf(choice)}`
			else "Pick a school",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(240, 44),
		BackgroundTransparency = if choice and not waiting then 0 else 0.5,
		ZIndex = 13,
	}, function()
		send(screens, ProgressState.confirmSchool(state, os.clock()))
	end)
	confirm.Active = choice ~= nil and not waiting
end

local function drawSpellbook(screens: Screens)
	local state = screens.state
	local backdrop = screens.spellbookBackdrop
	backdrop.Visible = state.spellbook.open
	local panel = backdrop:FindFirstChild("Panel") :: Frame
	clear(panel)
	if not state.spellbook.open then
		return
	end
	local tabs: Frame = make(
		"Frame",
		{ Parent = panel, Name = "Tabs", Size = UDim2.new(1, -52, 0, 44), BackgroundTransparency = 1, ZIndex = 12 }
	)
	list(tabs, Enum.FillDirection.Horizontal, 6)
	for index, tab in { "Deck", "Items" } do
		local active = state.spellbook.tab == tab
		button({
			Parent = tabs,
			Name = `{tab}Tab`,
			LayoutOrder = index,
			Text = tab,
			Size = UDim2.fromOffset(100, 44),
			BackgroundColor3 = color(if active then "Gold" else "SlateLight"),
			TextColor3 = color(if active then "Night" else "Parchment"),
			ZIndex = 13,
		}, function()
			local_(screens, function()
				ProgressState.setTab(state, tab :: any)
			end)
		end)
	end
	button({
		Parent = panel,
		Name = "CloseButton",
		Text = "X",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = color("SlateLight"),
		TextColor3 = color("Parchment"),
		ZIndex = 13,
	}, function()
		local_(screens, function()
			ProgressState.closeSpellbook(state)
			screens.inspectSpellId = nil
		end)
	end)

	local isDeck = state.spellbook.tab == "Deck"
	local body: ScrollingFrame = make("ScrollingFrame", {
		Parent = panel,
		Name = "Body",
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 1, if isDeck then -108 else -52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 12,
	})
	if isDeck then
		-- P8f: the deck as spell cards, a count under each.
		make("UIGridLayout", {
			Parent = body,
			CellSize = UDim2.fromOffset(ProgressScreens.DeckCard.X, ProgressScreens.DeckCard.Y + 48),
			CellPadding = UDim2.fromOffset(10, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		})
		make("UIPadding", { Parent = body, PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) })
	else
		list(body, nil, 6)
	end

	local function row(index: number, name: string): Frame
		return make("Frame", {
			Parent = body,
			Name = name,
			LayoutOrder = index,
			Size = UDim2.new(1, -10, 0, 52),
			BackgroundColor3 = color("Night"),
			ZIndex = 12,
		}, { corner(8) })
	end

	if isDeck then
		local cardW, cardH = ProgressScreens.DeckCard.X, ProgressScreens.DeckCard.Y
		for index, spell in ProgressState.spellRows(state) do
			local data = SpellConfig.get(spell.spellId)
			local cell: Frame = make("Frame", {
				Parent = body,
				Name = spell.spellId,
				LayoutOrder = index,
				BackgroundTransparency = 1,
				ZIndex = 13,
			})
			if data then
				local card = SpellCard.new(cell, "Card")
				card.button.ZIndex = 13
				card.button.Position = UDim2.fromOffset(0, 4)
				card.button.Size = UDim2.fromOffset(cardW, cardH)
				SpellCard.draw(card, data, cardW, cardH, "Standard", {
					affordable = true,
					dimmed = not spell.unlocked,
					selected = spell.copies > 0,
				})
				card.button.Activated:Connect(function()
					local_(screens, function()
						screens.inspectSpellId = if screens.inspectSpellId == spell.spellId then nil else spell.spellId
						screens.drawnVersion = -1 -- not ProgressState's: redraw anyway
					end)
				end)
			end
			if spell.lockText or spell.isNew then
				text({
					Parent = cell,
					Name = if spell.isNew then "New" else "Locked",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, math.floor(cardH * 0.42)),
					Size = UDim2.fromOffset(cardW - 16, if spell.isNew then 22 else 36),
					Text = if spell.isNew then "NEW" else "Unlocks at\n" .. (spell.lockText or ""),
					TextXAlignment = Enum.TextXAlignment.Center,
					Font = Enum.Font.GothamBold,
					TextSize = 13,
					BackgroundTransparency = 0.1,
					BackgroundColor3 = color(if spell.isNew then "Ember" else "Night"),
					TextColor3 = color("Parchment"),
					ZIndex = 40,
				})
			end
			local controls: Frame = make("Frame", {
				Parent = cell,
				Name = "Copies",
				Position = UDim2.fromOffset(0, cardH + 4),
				Size = UDim2.fromOffset(cardW, 44),
				BackgroundTransparency = 1,
				ZIndex = 13,
			})
			local minus = button({
				Parent = controls,
				Name = "Minus",
				Text = "-",
				Size = UDim2.fromOffset(44, 44),
				BackgroundTransparency = if spell.canRemove then 0 else 0.6,
				TextSize = 22,
				ZIndex = 13,
			}, function()
				local_(screens, function()
					ProgressState.changeCopies(state, spell.spellId, -1)
				end)
			end)
			minus.Active = spell.canRemove
			text({
				Parent = controls,
				Name = "Count",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.new(1, -96, 1, 0),
				Text = tostring(spell.copies),
				TextXAlignment = Enum.TextXAlignment.Center,
				Font = Enum.Font.GothamBold,
				TextSize = 18,
				TextColor3 = color(if spell.unlocked then "Parchment" else "Mist"),
				ZIndex = 13,
			})
			local plus = button({
				Parent = controls,
				Name = "Plus",
				Text = "+",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(44, 44),
				BackgroundTransparency = if spell.canAdd then 0 else 0.6,
				TextSize = 22,
				ZIndex = 13,
			}, function()
				local_(screens, function()
					ProgressState.changeCopies(state, spell.spellId, 1)
				end)
			end)
			plus.Active = spell.canAdd
		end
		-- P8f: the tapped card's details over the right half of the list; tap them to close.
		local inspected = if screens.inspectSpellId then SpellConfig.get(screens.inspectSpellId) else nil
		if inspected then
			local details = SpellCard.newDetails(panel)
			SpellCard.drawDetails(details, inspected, 0, 0, 0, 0, false)
			details.frame.ZIndex = 30
			details.frame.AnchorPoint = Vector2.new(1, 0)
			details.frame.Position = UDim2.new(1, 0, 0, 52)
			details.frame.Size = UDim2.new(0.55, 0, 1, -108)
			make("UISizeConstraint", { Parent = details.frame, MinSize = Vector2.new(260, 0) })
			button({
				Parent = details.frame,
				Name = "CloseDetails",
				Text = "",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 40,
			}, function()
				local_(screens, function()
					screens.inspectSpellId = nil
					screens.drawnVersion = -1
				end)
			end)
		end
		local status = ProgressState.deckStatus(state)
		local footer: Frame = make("Frame", {
			Parent = panel,
			Name = "Footer",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 48),
			BackgroundTransparency = 1,
			ZIndex = 12,
		})
		text({
			Parent = footer,
			Name = "Status",
			Size = UDim2.new(1, -150, 1, 0),
			Text = status.message,
			TextSize = 15,
			ZIndex = 13,
		})
		local save = button({
			Parent = footer,
			Name = "SaveButton",
			Text = "Save deck",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(140, 44),
			BackgroundTransparency = if status.canSave then 0 else 0.5,
			ZIndex = 13,
		}, function()
			send(screens, ProgressState.saveDeck(state))
		end)
		save.Active = status.canSave
	else
		local stats = ProgressState.battleStatsText(state)
		if stats then
			text({
				Parent = body,
				Name = "BattleStats",
				LayoutOrder = -1,
				Size = UDim2.new(1, -10, 0, 30),
				Text = stats,
				Font = Enum.Font.GothamBold,
				TextColor3 = color("Gold"),
				ZIndex = 13,
			})
		end
		local items = ProgressState.itemRows(state)
		if #items == 0 then
			text({
				Parent = body,
				Name = "Empty",
				Size = UDim2.new(1, -10, 0, 44),
				Text = "No items yet. Win battles and finish quests to find some.",
				TextColor3 = color("Mist"),
				ZIndex = 13,
			})
		end
		for index, item in items do
			local r = row(index, item.itemId)
			text({
				Parent = r,
				Name = "Name",
				Position = UDim2.fromOffset(12, 4),
				Size = UDim2.new(1, -150, 0, 22),
				Text = if item.count > 1 then `{item.name}  x{item.count}` else item.name,
				Font = Enum.Font.GothamBold,
				TextSize = 16,
				ZIndex = 13,
			})
			text({
				Parent = r,
				Name = "Detail",
				Position = UDim2.fromOffset(12, 26),
				Size = UDim2.new(1, -150, 0, 22),
				Text = item.detail,
				TextColor3 = color("Mist"),
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 13,
			})
			if item.equipped or item.canEquip then
				button({
					Parent = r,
					Name = "EquipButton",
					Text = if item.equipped then "Unequip" else "Equip",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -6, 0.5, 0),
					Size = UDim2.fromOffset(120, 44),
					BackgroundColor3 = color(if item.equipped then "SlateLight" else "Gold"),
					TextColor3 = color(if item.equipped then "Parchment" else "Night"),
					ZIndex = 13,
				}, function()
					send(screens, ProgressState.tapItem(state, item.itemId))
				end)
			elseif item.reason then
				text({
					Parent = r,
					Name = "Reason",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -8, 0.5, 0),
					Size = UDim2.fromOffset(130, 44),
					Text = item.reason,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = color("Mist"),
					ZIndex = 13,
				})
			end
		end
	end
end

local function closeButton(screens: Screens, panel: Frame, onTap: () -> ())
	button({
		Parent = panel,
		Name = "CloseButton",
		Text = "X",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = color("SlateLight"),
		TextColor3 = color("Parchment"),
		ZIndex = 13,
	}, function()
		local_(screens, onTap)
	end)
end

-- NPC dialogue: who is talking and what they say on the left, the choices on the right.
local function drawDialogue(screens: Screens)
	local state = screens.state
	local backdrop = screens.dialogueBackdrop
	local view = ProgressState.dialogueView(state)
	backdrop.Visible = view ~= nil
	local panel = backdrop:FindFirstChild("Panel") :: Frame
	clear(panel)
	if not view then
		return
	end
	text({
		Parent = panel,
		Name = "Speaker",
		Size = UDim2.new(1, -52, 0, 28),
		Text = view.name,
		Font = Enum.Font.GothamBold,
		TextSize = 20,
		TextColor3 = color("Gold"),
		ZIndex = 12,
	})
	closeButton(screens, panel, function()
		ProgressState.tapDialogue(state, "close")
	end)
	local said = text({
		Parent = panel,
		Name = "Text",
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(0.58, -12, 1, -50),
		Text = view.text,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextScaled = true,
		ZIndex = 12,
	})
	make("UITextSizeConstraint", { Parent = said, MinTextSize = 14, MaxTextSize = 18 })
	local choices: ScrollingFrame = make("ScrollingFrame", {
		Parent = panel,
		Name = "Choices",
		Position = UDim2.new(0.58, 0, 0, 50),
		Size = UDim2.new(0.42, 0, 1, -50),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 12,
	})
	list(choices, nil, 6)
	for index, choice in view.choices do
		local b = button({
			Parent = choices,
			Name = `Choice_{choice.id}`,
			LayoutOrder = index,
			Text = choice.label,
			Size = UDim2.new(1, -10, 0, 44),
			BackgroundColor3 = color(if choice.primary then "Gold" else "SlateLight"),
			TextColor3 = color(if choice.primary then "Night" else "Parchment"),
			TextScaled = true,
			ZIndex = 13,
		}, function()
			local request = ProgressState.tapDialogue(state, choice.id)
			if request then
				send(screens, request)
			else
				screens.handlers.onChanged()
			end
		end)
		make("UITextSizeConstraint", { Parent = b, MinTextSize = 14, MaxTextSize = 16 })
		make("UIPadding", { Parent = b, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
	end
end

-- Quest log: one row per quest that isn't locked, hand-ins first.
local function drawQuestLog(screens: Screens)
	local state = screens.state
	local backdrop = screens.questBackdrop
	backdrop.Visible = state.questLog.open
	local panel = backdrop:FindFirstChild("Panel") :: Frame
	clear(panel)
	if not state.questLog.open then
		return
	end
	text({
		Parent = panel,
		Name = "Title",
		Size = UDim2.new(1, -52, 0, 44),
		Text = "Quests",
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		ZIndex = 12,
	})
	closeButton(screens, panel, function()
		ProgressState.closeQuestLog(state)
	end)
	local body: ScrollingFrame = make("ScrollingFrame", {
		Parent = panel,
		Name = "Body",
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 1, -52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 12,
	})
	list(body, nil, 6)
	local rows = ProgressState.questRows(state)
	if #rows == 0 then
		text({
			Parent = body,
			Name = "Empty",
			Size = UDim2.new(1, -10, 0, 44),
			Text = "No quests yet. Talk to Professor Sorrel in the academy courtyard.",
			TextColor3 = color("Mist"),
			ZIndex = 13,
		})
	end
	for index, row in rows do
		local done = row.status == "Complete"
		local r: Frame = make("Frame", {
			Parent = body,
			Name = row.id,
			LayoutOrder = index,
			Size = UDim2.new(1, -10, 0, 74),
			BackgroundColor3 = color("Night"),
			BackgroundTransparency = if done then 0.5 else 0,
			ZIndex = 12,
		}, { corner(8) })
		text({
			Parent = r,
			Name = "Name",
			Position = UDim2.fromOffset(12, 4),
			Size = UDim2.new(1, -150, 0, 22),
			Text = row.title,
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = color(if done then "Mist" else "Parchment"),
			ZIndex = 13,
		})
		text({
			Parent = r,
			Name = "Status",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 4),
			Size = UDim2.fromOffset(130, 22),
			Text = row.statusText,
			TextXAlignment = Enum.TextXAlignment.Right,
			Font = Enum.Font.GothamBold,
			TextColor3 = color(if row.status == "ReadyToTurnIn" then "Gold" else "Mist"),
			ZIndex = 13,
		})
		text({
			Parent = r,
			Name = "Objective",
			Position = UDim2.fromOffset(12, 27),
			Size = UDim2.new(1, -24, 0, 20),
			Text = row.objective,
			TextSize = 15,
			ZIndex = 13,
		})
		text({
			Parent = r,
			Name = "Summary",
			Position = UDim2.fromOffset(12, 49),
			Size = UDim2.new(1, -24, 0, 20),
			Text = row.summary,
			TextColor3 = color("Mist"),
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			ZIndex = 13,
		})
	end
end

-- Call every frame. Redraws only what changed. `inBattle`: the battle HUD is showing, so stay out of its way.
function ProgressScreens.render(screens: Screens, now: number, inBattle: boolean)
	screens.gui.Enabled = not inBattle
	if inBattle then
		return
	end
	local state = screens.state
	ProgressState.expireSchoolWait(state, now) -- P10j
	local toastCount = #ProgressState.toasts(state, now)
	if state.version ~= screens.drawnVersion then
		screens.drawnVersion = state.version
		drawBadge(screens)
		drawPicker(screens)
		drawSpellbook(screens)
		drawDialogue(screens)
		drawQuestLog(screens)
		drawToasts(screens, now)
		screens.toastCount = toastCount
	elseif toastCount ~= screens.toastCount then
		screens.toastCount = toastCount
		drawToasts(screens, now)
	end
end

return table.freeze(ProgressScreens)
