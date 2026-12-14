--!strict
-- Progress screens (U20). Owner: U. Draws ProgressState: the level badge and quest tracker, reward and quest
-- messages, the school picker, the spellbook (deck and items), NPC dialogue and the quest log. Holds no rules: taps go to the handlers, which ask ProgressState what to send.
-- Rebuilt only when the state's version changes. Hidden while a battle is on screen.
-- Sizes: every tap target is at least 44 px; text is at least 14 px. Panels shrink with the screen (Scale sizes
-- with a max size), so the same layout works on phones and desktops.

local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SpellDetails = require("@game/ReplicatedStorage/Shared/Spells/SpellDetails")
local SpellCard = require("./SpellCard")
local ProgressState = require("./ProgressState")
local DevActions = require("@game/ReplicatedStorage/Shared/Progression/DevActions")
local HudLayout = require("./HudLayout")
local SchoolLayout = require("./SchoolLayout")
local SchoolSelect = require("./SchoolSelect")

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
	schoolSelect: SchoolSelect.Select?, -- P10k: while the picker is open
	spellbookBackdrop: Frame,
	dialogueBackdrop: Frame,
	questBackdrop: Frame,
	devBackdrop: Frame, -- P10m: the owner's developer panel
	drawnVersion: number,
	toastCount: number,
	inspectSpellId: string?, -- P8f: the deck card whose details are open (tap a card; tap the details to close)
}

local ProgressScreens = {}

ProgressScreens.DeckCard = Vector2.new(124, 172) -- P8f: a deck card's size in the spellbook (px)
-- P10l: the badge (level, buttons, tracker) on phones (HudLayout's phone layout: under CompactHeight). 220 x 140 took
-- a fifth of an iPhone's screen.
ProgressScreens.PhoneBadgeScale = 0.72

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
	}, {
		-- P10l (iOS playtest: the badge took too much of a phone's screen): ProgressScreens.render scales it down on
		-- short screens.
		make("UIScale", { Name = "Scale" }),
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
	-- P10l: a button: a click follows the next quest (the arrow points at the followed one).
	local tracker: TextButton = make("TextButton", {
		Parent = badge,
		Name = "Tracker",
		Position = UDim2.fromOffset(0, 116),
		Size = UDim2.fromOffset(300, 24),
		AutoButtonColor = true,
		BackgroundTransparency = 0.25,
		BackgroundColor3 = color("Night"),
		Font = Enum.Font.Gotham,
		TextColor3 = color("Parchment"),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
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

	local pickerBackdrop = modal(gui, "SchoolPicker", SchoolLayout.MaxPanel.w, SchoolLayout.MaxPanel.h) -- P10k
	local spellbookBackdrop = modal(gui, "Spellbook", 720, 520)
	local dialogueBackdrop = modal(gui, "Dialogue", 680, 300)
	local questBackdrop = modal(gui, "QuestLog", 640, 440)
	local devBackdrop = modal(gui, "DevPanel", 560, 340) -- P10m

	gui.Parent = playerGui
	local screens: Screens = {
		gui = gui,
		state = state,
		handlers = handlers,
		badge = badge,
		toastList = toastList,
		pickerBackdrop = pickerBackdrop,
		schoolSelect = nil,
		spellbookBackdrop = spellbookBackdrop,
		dialogueBackdrop = dialogueBackdrop,
		questBackdrop = questBackdrop,
		devBackdrop = devBackdrop,
		drawnVersion = -1,
		toastCount = -1,
	}
	tracker.Activated:Connect(function()
		ProgressState.trackNext(state)
		handlers.onChanged()
	end)
	return screens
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
	if ProgressState.isDev(state) then
		-- P10m: the developer panel, for the game's owner only (the server decides who: ProgressView.dev).
		button({
			Parent = buttons,
			Name = "DevButton",
			Text = "Dev",
			Size = UDim2.fromOffset(56, 44),
			LayoutOrder = 3,
			BackgroundColor3 = color("Night"),
			TextColor3 = color("Gold"),
		}, function()
			local_(screens, function()
				ProgressState.openDev(state)
			end)
		end)
	end
	local tracker = screens.badge:FindFirstChild("Tracker") :: TextButton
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

-- P10k: the school selection screen (SchoolSelect), built when the picker opens and removed when it closes.
local function pickerHandlers(screens: Screens): SchoolSelect.Handlers
	local state = screens.state
	local function act(f: () -> ())
		return function()
			local_(screens, f)
		end
	end
	return {
		hover = function(school: string?)
			local_(screens, function()
				ProgressState.hoverSchool(state, school)
			end)
		end,
		select = function(school: string)
			local_(screens, function()
				ProgressState.chooseSchoolCard(state, school)
			end)
		end,
		explore = function(on: boolean)
			local_(screens, function()
				ProgressState.exploreSpells(state, on)
			end)
		end,
		ask = act(function()
			ProgressState.askToConfirm(state)
		end),
		cancel = act(function()
			ProgressState.cancelConfirm(state)
		end),
		confirm = function()
			send(screens, ProgressState.confirmSchool(state, os.clock()))
		end,
		later = act(function()
			ProgressState.decideLater(state)
		end),
	}
end

local function drawPicker(screens: Screens)
	local state = screens.state
	local backdrop = screens.pickerBackdrop
	backdrop.Visible = state.picker.open
	if not state.picker.open then
		if screens.schoolSelect then
			SchoolSelect.destroy(screens.schoolSelect)
			screens.schoolSelect = nil
		end
		return
	end
	local select = screens.schoolSelect
	if not select then
		select = SchoolSelect.new(backdrop:FindFirstChild("Panel") :: Frame, pickerHandlers(screens))
		screens.schoolSelect = select
	end
	SchoolSelect.update(select :: SchoolSelect.Select, state, os.clock())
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
	for index, tab in { "Deck", "Items", "Reactions" } do -- P10p: Reactions
		local active = state.spellbook.tab == tab
		button({
			Parent = tabs,
			Name = `{tab}Tab`,
			LayoutOrder = index,
			Text = tab,
			Size = UDim2.fromOffset(if tab == "Reactions" then 120 else 100, 44),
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
	elseif state.spellbook.tab == "Reactions" then
		-- P10p: the reaction guide, from the registry.
		for index, entry in SpellDetails.reactionGuide() do
			local r: Frame = make("Frame", {
				Parent = body,
				Name = entry.id,
				LayoutOrder = index,
				Size = UDim2.new(1, -10, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = color("Night"),
				ZIndex = 12,
			}, { corner(8) })
			make("UIPadding", {
				Parent = r,
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 8),
				PaddingLeft = UDim.new(0, 12),
				PaddingRight = UDim.new(0, 12),
			})
			list(r, nil, 2)
			text({
				Parent = r,
				Name = "Title",
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 22),
				Text = `{entry.title}  ·  {entry.kind}`,
				Font = Enum.Font.GothamBold,
				TextSize = 16,
				TextColor3 = color("Gold"),
				ZIndex = 13,
			})
			for i, line in entry.lines do
				text({
					Parent = r,
					Name = `Line{i}`,
					LayoutOrder = 1 + i,
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					TextWrapped = true,
					Text = line,
					TextSize = 14,
					TextColor3 = color(if i == 1 then "Mist" else "Parchment"),
					ZIndex = 13,
				})
			end
		end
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
		Size = UDim2.new(1, -184, 0, 44),
		Text = "Quests",
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		ZIndex = 12,
	})
	-- P10l: the quest arrow setting, beside Close (saved with progress).
	local arrowOn = ProgressState.questArrowOn(state)
	button({
		Parent = panel,
		Name = "ArrowSetting",
		Text = if arrowOn then "Arrow: On" else "Arrow: Off",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -52, 0, 0),
		Size = UDim2.fromOffset(124, 44),
		BackgroundColor3 = color(if arrowOn then "Gold" else "SlateLight"),
		TextColor3 = color(if arrowOn then "Night" else "Parchment"),
		TextSize = 15,
		ZIndex = 13,
	}, function()
		send(screens, ProgressState.toggleQuestArrow(state))
	end)
	closeButton(screens, panel, function()
		ProgressState.closeQuestLog(state)
	end)
	local followed = ProgressState.tracked(state)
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
		-- P10l: Track follows this quest with the arrow and the tracker.
		local trackable = row.status ~= "Complete"
		if trackable then
			local following = followed ~= nil and followed.questId == row.id
			button({
				Parent = r,
				Name = "Track",
				Text = if following then "Tracking" else "Track",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, 30),
				Size = UDim2.fromOffset(96, 36),
				AutoButtonColor = not following,
				BackgroundColor3 = color(if following then "Gold" else "SlateLight"),
				TextColor3 = color(if following then "Night" else "Parchment"),
				TextSize = 14,
				ZIndex = 13,
			}, function()
				local_(screens, function()
					ProgressState.track(state, row.id)
				end)
			end)
		end
		local textWidth = if trackable then -124 else -24
		text({
			Parent = r,
			Name = "Objective",
			Position = UDim2.fromOffset(12, 27),
			Size = UDim2.new(1, textWidth, 0, 20),
			Text = row.objective,
			TextSize = 15,
			ZIndex = 13,
		})
		text({
			Parent = r,
			Name = "Summary",
			Position = UDim2.fromOffset(12, 49),
			Size = UDim2.new(1, textWidth, 0, 20),
			Text = row.summary,
			TextColor3 = color("Mist"),
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			ZIndex = 13,
		})
	end
end

-- P10m: the developer panel: a grid of shortcuts that change the real save (the server checks who is asking).
local function drawDevPanel(screens: Screens)
	local state = screens.state
	local backdrop = screens.devBackdrop
	local open = state.dev.open and ProgressState.isDev(state)
	backdrop.Visible = open
	local panel = backdrop:FindFirstChild("Panel") :: Frame
	clear(panel)
	if not open then
		return
	end
	local view = state.view :: any
	text({
		Parent = panel,
		Name = "Title",
		Size = UDim2.new(1, -52, 0, 26),
		Text = "Developer",
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		ZIndex = 12,
	})
	local followed = ProgressState.tracked(state)
	text({
		Parent = panel,
		Name = "Status",
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, -52, 0, 18),
		Text = `Level {view.level}  ·  {view.currency} Glimmer  ·  Following: {if followed
			then followed.title
			else "nothing"}`,
		TextColor3 = color("Mist"),
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 12,
	})
	closeButton(screens, panel, function()
		ProgressState.closeDev(state)
	end)
	local grid: Frame = make("Frame", {
		Parent = panel,
		Name = "Actions",
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 1, -76),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})
	make("UIGridLayout", {
		Parent = grid,
		CellSize = UDim2.new(0.5, -4, 0, 44),
		CellPadding = UDim2.fromOffset(8, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	for index, action in DevActions.List do
		local armed = state.dev.armed == action.id
		button({
			Parent = grid,
			Name = action.id,
			Text = ProgressState.devLabel(state, action.id),
			LayoutOrder = index,
			BackgroundColor3 = color(if armed then "Ember" elseif action.confirm then "Night" else "SlateLight"),
			TextColor3 = color("Parchment"),
			TextSize = 15,
			ZIndex = 13,
		}, function()
			send(screens, ProgressState.devPress(state, action.id, os.clock()))
			screens.handlers.onChanged()
		end)
	end
	text({
		Parent = panel,
		Name = "Note",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "Only you see this. It changes your real save; red buttons need a second tap.",
		TextColor3 = color("Mist"),
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 12,
	})
end

-- Call every frame. Redraws only what changed. `inBattle`: the battle HUD is showing, so stay out of its way.
function ProgressScreens.render(screens: Screens, now: number, inBattle: boolean)
	screens.gui.Enabled = not inBattle
	if inBattle then
		return
	end
	local badgeScale = screens.badge:FindFirstChild("Scale") :: UIScale
	local phone = screens.gui.AbsoluteSize.Y < HudLayout.Rules.CompactHeight
	local wantScale = if phone then ProgressScreens.PhoneBadgeScale else 1
	if badgeScale.Scale ~= wantScale then
		badgeScale.Scale = wantScale
	end
	local state = screens.state
	ProgressState.expireSchoolWait(state, now) -- P10j
	ProgressState.expireDevArm(state, now) -- P10m (now is os.clock, as in devPress)
	local toastCount = #ProgressState.toasts(state, now)
	if state.version ~= screens.drawnVersion then
		screens.drawnVersion = state.version
		drawBadge(screens)
		drawPicker(screens)
		drawSpellbook(screens)
		drawDialogue(screens)
		drawQuestLog(screens)
		drawDevPanel(screens) -- P10m
		drawToasts(screens, now)
		screens.toastCount = toastCount
	elseif toastCount ~= screens.toastCount then
		screens.toastCount = toastCount
		drawToasts(screens, now)
	end
	if screens.schoolSelect then
		SchoolSelect.step(screens.schoolSelect, now) -- P10k
	end
end

return table.freeze(ProgressScreens)
