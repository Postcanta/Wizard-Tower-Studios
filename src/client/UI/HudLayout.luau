--!strict
-- Mobile-first battle HUD layout (U00). Owner: U. Pure math, no Instances: given the screen size and the
-- safe-area insets, returns pixel rectangles for every HUD region. U10 turns these into GUI objects and
-- recomputes on resize/rotation. Landscape only (Roblox mobile games run landscape).
--
--  +--------------------------------------------------------------+
--  |                [ Round 3 · Planning · 0:24 ]                 |  topBar
--  | [P1 name   ♥ ▮▮▮▮ ◆3]                    [Hollow Sentinel ♥ ▮▮▮] |  party / enemy
--  | [P2 name   ♥ ▮▮▮  ◆2]                                          |
--  |                     (battle view: arena)                      |
--  |              "Choose a target for Cinder Bolt"               |  hint
--  |   [card][card][card][card][card]                    [ PASS ] |  hand / pass
--  +--------------------------------------------------------------+

export type Rect = { x: number, y: number, w: number, h: number }
export type Insets = { left: number, top: number, right: number, bottom: number }
export type Layout = {
	topBar: Rect,
	party: Rect,
	partyRows: { Rect },
	enemy: Rect,
	enemyRows: { Rect },
	battleView: Rect, -- open area where the 3D arena shows; nothing else is drawn here
	hint: Rect,
	-- P8b: the fighter details panel (P8a's card details moved onto the card: see zoomLane). Bigger screens: above the
	-- hint between the side panels. Phones: everything above the hand, shown only while a row is held down.
	inspect: Rect,
	-- P8a2: a picked card (or, with a mouse, the card under it) keeps its shape and grows to zoomWidth x zoomHeight
	-- (HudLayout.zoomRect), within `zoomLane` (between the side panels, below the log toggle, down to the hand's
	-- bottom), so it never covers the panels, the top bar or Pass.
	zoomLane: Rect,
	zoomWidth: number,
	zoomHeight: number,
	-- P8c: tapping the top bar opens the full battle log; this is its tap area (the top bar, at least a touch target
	-- tall, hanging into the open battle view on phones). The open log covers `logPanel`.
	logToggle: Rect,
	logPanel: Rect,
	hand: Rect,
	cards: { Rect },
	pass: Rect,
	-- P15, finite decks: the deck counter (tap: the deck list) right above Pass, and Discard above it.
	deck: Rect,
	discard: Rect,
	compact: boolean, -- phone-sized screen
	-- P8d: how much room text gets (1 = default). The player's Text Size setting asks for more; it is lowered as far
	-- as needed (never below 1) for the side panels to fit above the hand and leave a usable hint line.
	textScale: number,
}

local HudLayout = {}

HudLayout.Rules = table.freeze({
	MinTouchTarget = 44, -- px, smallest tappable size on any side
	MinCardWidth = 64,
	CardAspect = 0.72, -- width / height
	CompactCardAspect = 1, -- phones: square cards, so names get a full line under the cost badge (ALL11 phone test)
	MinCardNameWidth = 80, -- px across the card name, enough for each word of a spell name at 14 px
	MinPanelWidth = 180, -- party/enemy rows: room for "1100 / 1100" beside the health bar at 14 px
	CompactRowHeight = 52, -- phone rows: name, bar and health, status, each a full 14 px line
	MaxHandCards = 5,
	MinBattleViewShare = 0.3, -- battle view must be at least this share of the safe-area height (below the Roblox top bar)
	CompactHeight = 500, -- below this screen height: phone layout
	MinTextSize = 14,
	InspectMaxWidth = 460, -- P8a
	ZoomScale = 1.6, -- P8a2: a picked card grows this many times, keeping its shape (P8f: phones: portrait)...
	ZoomMinWidth = 200, -- ...to at least this wide (px at text 1: room for its words on phones' small cards)
	-- P10l (iOS playtest: a picked card covered the fight): phones: a grown card is at most this share of the screen's
	-- height (was the whole lane above the hand, about 70% of an iPhone's).
	ZoomPhoneMaxShare = 0.56,
	MinHintWidth = 240, -- P8d: with bigger text the hint keeps this much room between the panels (ALL11 phone width)
	InspectHeight = 190, -- P8a, P8b: title, header and up to eight 14 px lines (P8d: nine at the largest text size)
	LogPanelMaxWidth = 560, -- P8c
})

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

local function clamp(value: number, low: number, high: number): number
	return math.max(low, math.min(high, value))
end

-- P8d: room to give text for each Roblox Text Size setting (GuiService.PreferredTextSize). Roblox doesn't publish its
-- factors, so these are our estimates; the engine scales the text itself and these keep the boxes around it big enough.
HudLayout.TextScales = table.freeze({
	Medium = 1,
	Large = 1.15,
	Larger = 1.3,
	Largest = 1.5,
} :: { [string]: number })

function HudLayout.compute(
	width: number,
	height: number,
	insets: Insets,
	partySize: number?,
	enemyCount: number?,
	textScale: number?
): Layout
	local rules = HudLayout.Rules
	local compact = height < rules.CompactHeight
	local margin = if compact then 8 else 16
	local gap = if compact then 6 else 10

	local left = insets.left + margin
	local top = insets.top + margin
	local right = width - insets.right - margin
	local bottom = height - insets.bottom - margin
	local usableW = right - left
	local usableH = bottom - top

	-- Pass button, bottom right.
	local passW = if compact then 84 else 120
	local passH = if compact then 52 else 64
	local pass = rect(right - passW, bottom - passH, passW, passH)
	local deckH = rules.MinTouchTarget
	local deck = rect(pass.x, pass.y - gap - deckH, passW, deckH)
	local discard = rect(pass.x, deck.y - gap - deckH, passW, deckH)

	-- Hand: up to five cards, bottom left, shrinking to fit beside the Pass button.
	local cardH = clamp(usableH * 0.3, 96, 200)
	local aspect = if compact then rules.CompactCardAspect else rules.CardAspect
	local cardW = cardH * aspect
	local handMaxW = usableW - passW - gap * 2
	local needed = rules.MaxHandCards * cardW + (rules.MaxHandCards - 1) * gap
	if needed > handMaxW then
		cardW = math.max(rules.MinCardWidth, (handMaxW - (rules.MaxHandCards - 1) * gap) / rules.MaxHandCards)
		cardH = cardW / aspect
	end
	-- Whole pixels before placing, so the cards line up exactly inside the hand.
	cardW, cardH = math.floor(cardW), math.floor(cardH)
	local handW = rules.MaxHandCards * cardW + (rules.MaxHandCards - 1) * gap
	local handX = math.floor(left + (handMaxW - handW) / 2)
	local hand = rect(handX, bottom - cardH, handW, cardH)
	local cards = {}
	for i = 1, rules.MaxHandCards do
		table.insert(cards, rect(handX + (i - 1) * (cardW + gap), bottom - cardH, cardW, cardH))
	end

	-- P8d: the biggest text room (up to the player's setting) whose panels fit above the hand with a usable hint.
	local rowCount = math.max(partySize or 2, enemyCount or 1)
	local function sizes(s: number): (number, number, number, number)
		local rowH = math.floor((if compact then rules.CompactRowHeight else 56) * s)
		local barH = math.floor((if compact then 36 else 48) * s)
		local panel = clamp(usableW * 0.24, rules.MinPanelWidth * s, 300 * s)
		local hintHeight = math.floor((if compact then 24 else 32) * s)
		return rowH, barH, panel, hintHeight
	end
	local scale = math.max(1, textScale or 1)
	while scale > 1 do
		local rowH, barH, panel = sizes(scale)
		local panelsEnd = top + barH + gap + rowCount * rowH + (rowCount - 1) * gap
		local hintW = usableW - 2 * (panel + gap)
		if panelsEnd <= hand.y - gap and hintW >= rules.MinHintWidth then
			break
		end
		scale = math.max(1, scale - 0.05)
	end
	local rowHeight, topBarH, panelW, hintH = sizes(scale)

	-- Top bar: round, phase and timer.
	local topBar = rect(left + usableW * 0.3, top, usableW * 0.4, topBarH)

	-- Hint line above the hand, between the side panels so two party rows never run into it on short phones.
	local hint = rect(left + panelW + gap, hand.y - gap - hintH, usableW - 2 * (panelW + gap), hintH)

	local panelTop = top + topBarH + gap
	local function rows(x: number, count: number): (Rect, { Rect })
		local list = {}
		for i = 1, count do
			table.insert(list, rect(x, panelTop + (i - 1) * (rowHeight + gap), panelW, rowHeight))
		end
		return rect(x, panelTop, panelW, count * rowHeight + (count - 1) * gap), list
	end
	local party, partyRows = rows(left, partySize or 2)
	local enemy, enemyRows = rows(right - panelW, enemyCount or 1)

	-- Battle view: between the top bar and the hint, full width (panels overlap its top corners).
	local viewTop = top + topBarH + gap
	local battleView = rect(left, viewTop, usableW, hint.y - gap - viewTop)

	-- P8b: fighter details, over the lower battle view and never above the top bar (phones: all of it above the hand).
	local inspect
	if compact then
		inspect = rect(left, top, usableW, hand.y - gap - top)
	else
		local inspectW = math.min(hint.w, rules.InspectMaxWidth)
		local inspectH = math.min(math.floor(rules.InspectHeight * scale), hint.y - gap - viewTop)
		inspect = rect(hint.x + (hint.w - inspectW) / 2, hint.y - gap - inspectH, inspectW, inspectH)
	end

	-- P8c: the full log: like the card details on phones (everything above the hand); bigger screens: the middle of
	-- the battle view, between the side panels.
	local logToggle = rect(topBar.x, topBar.y, topBar.w, math.max(topBar.h, rules.MinTouchTarget))

	-- P8a2: room for an enlarged card.
	local laneTop = math.max(viewTop, logToggle.y + logToggle.h + gap)
	local zoomLane = rect(hint.x, laneTop, hint.w, bottom - laneTop)
	local grow = math.max(rules.ZoomScale, rules.ZoomMinWidth * scale / cardW)
	grow = math.min(grow, zoomLane.w / cardW, zoomLane.h / cardH)
	local zoomWidth, zoomHeight = math.floor(cardW * grow), math.floor(cardH * grow)
	if compact then
		-- P8f: phones' small cards are square only for want of width; grown, a card takes the portrait shape of the
		-- standard card (SpellCard) as tall as its width asks, within the lane.
		zoomHeight =
			math.min(zoomLane.h, math.floor(zoomWidth / rules.CardAspect), math.floor(height * rules.ZoomPhoneMaxShare))
		zoomWidth = math.floor(zoomHeight * rules.CardAspect)
	end
	local logPanel
	if compact then
		logPanel = inspect
	else
		local logW = math.min(hint.w, rules.LogPanelMaxWidth)
		logPanel = rect(hint.x + (hint.w - logW) / 2, viewTop, logW, hint.y - gap - viewTop)
	end

	return {
		topBar = topBar,
		party = party,
		partyRows = partyRows,
		enemy = enemy,
		enemyRows = enemyRows,
		battleView = battleView,
		hint = hint,
		inspect = inspect,
		logToggle = logToggle,
		logPanel = logPanel,
		zoomLane = zoomLane,
		zoomWidth = zoomWidth,
		zoomHeight = zoomHeight,
		hand = hand,
		cards = cards,
		pass = pass,
		deck = deck,
		discard = discard,
		compact = compact,
		textScale = scale,
	}
end

-- P8a2: card `index` grown, standing on the hand's bottom and centered over its slot: within the hand while it stays
-- below the side panels, else within the lane between them.
function HudLayout.zoomRect(layout: Layout, index: number): Rect
	local card, lane, w, h = layout.cards[index], layout.zoomLane, layout.zoomWidth, layout.zoomHeight
	local top = card.y + card.h - h
	local panels = math.max(layout.party.y + layout.party.h, layout.enemy.y + layout.enemy.h)
	local low, high = lane.x, lane.x + lane.w
	if top > panels and layout.hand.w >= w then
		low, high = layout.hand.x, layout.hand.x + layout.hand.w
	end
	local x = clamp(card.x + card.w / 2 - w / 2, low, high - w)
	return rect(x, top, w, h)
end

return table.freeze(HudLayout)
