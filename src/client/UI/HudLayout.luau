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
	-- P8a: the card details panel. Bigger screens: above the hint between the side panels. Phones: everything above
	-- the hand, shown only while a card is held down (it covers the targets).
	inspect: Rect,
	-- P8c: tapping the top bar opens the full battle log; this is its tap area (the top bar, at least a touch target
	-- tall, hanging into the open battle view on phones). The open log covers `logPanel`.
	logToggle: Rect,
	logPanel: Rect,
	hand: Rect,
	cards: { Rect },
	pass: Rect,
	compact: boolean, -- phone-sized screen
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
	InspectHeight = 168, -- P8a: title, header and up to seven 14 px lines
	LogPanelMaxWidth = 560, -- P8c
})

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

local function clamp(value: number, low: number, high: number): number
	return math.max(low, math.min(high, value))
end

function HudLayout.compute(
	width: number,
	height: number,
	insets: Insets,
	partySize: number?,
	enemyCount: number?
): Layout
	local rules = HudLayout.Rules
	local compact = height < rules.CompactHeight
	local margin = if compact then 8 else 16
	local gap = if compact then 6 else 10
	local rowHeight = if compact then rules.CompactRowHeight else 56

	local left = insets.left + margin
	local top = insets.top + margin
	local right = width - insets.right - margin
	local bottom = height - insets.bottom - margin
	local usableW = right - left
	local usableH = bottom - top

	-- Top bar: round, phase and timer.
	local topBarH = if compact then 36 else 48
	local topBar = rect(left + usableW * 0.3, top, usableW * 0.4, topBarH)

	-- Pass button, bottom right.
	local passW = if compact then 84 else 120
	local passH = if compact then 52 else 64
	local pass = rect(right - passW, bottom - passH, passW, passH)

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

	-- Party (left) and enemy (right) panels under the top bar.
	local panelW = clamp(usableW * 0.24, rules.MinPanelWidth, 300)

	-- Hint line above the hand, between the side panels so two party rows never run into it on short phones.
	local hintH = if compact then 24 else 32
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

	-- P8a: card details, over the lower battle view and never above the top bar (phones: all of it above the hand).
	local inspect
	if compact then
		inspect = rect(left, top, usableW, hand.y - gap - top)
	else
		local inspectW = math.min(hint.w, rules.InspectMaxWidth)
		local inspectH = math.min(rules.InspectHeight, hint.y - gap - viewTop)
		inspect = rect(hint.x + (hint.w - inspectW) / 2, hint.y - gap - inspectH, inspectW, inspectH)
	end

	-- P8c: the full log: like the card details on phones (everything above the hand); bigger screens: the middle of
	-- the battle view, between the side panels.
	local logToggle = rect(topBar.x, topBar.y, topBar.w, math.max(topBar.h, rules.MinTouchTarget))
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
		hand = hand,
		cards = cards,
		pass = pass,
		compact = compact,
	}
end

return table.freeze(HudLayout)
