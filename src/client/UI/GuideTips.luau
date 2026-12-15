--!strict
-- P10c: which battle tip to show, and where (GuideConfig has the tips). Owner: U. Pure, no Instances: BattleClient
-- feeds it the battle view each frame and the player's guide state from their progress updates; GuideHud draws it.
--
-- One tip at a time: the first unseen one (GuideConfig.Tips order) that matters right now. A tip counts as seen when
-- the player taps "Got it", or when what it asks for happens (it stops mattering: a card picked, a target chosen, the
-- round played). Picking a card also covers the welcome and the hand tip. Nothing shows until the server's guide state
-- has arrived, nor once tips are off (skipped, or past the player's first battles).

local BattleState = require("./BattleState")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local HudLayout = require("./HudLayout")

export type Context = {
	visible: boolean, -- the battle screen is up
	planning: boolean, -- players are choosing this round's spells
	round: number,
	guided: boolean, -- the guided first battle (GuideConfig.Encounter)
	players: number,
	picked: boolean, -- a card is picked (waiting for its target)
	cards: number, -- cards in hand
	cardsLocked: boolean,
	teamUps: boolean, -- a card in hand can set off or set up a team-up
	enemyPlans: boolean, -- an enemy shows a plan
	finite: boolean, -- P17: this player's deck is finite (the deck counter shows)
	wand: boolean, -- P17: the player has the wand
}

export type Guide = {
	known: boolean, -- the server's guide state has arrived
	tipsOn: boolean,
	seen: { [string]: boolean },
	current: string?, -- the tip on screen
	shownRound: number, -- the round it came up in (a tip lasts at most one round)
}

-- Where a tip goes: its top-left (x, y) moved by (anchorX, anchorY) of its own size, like a GuiObject's AnchorPoint,
-- `width` across, plus the HUD region it points at (drawn as a highlight).
export type Placement = {
	x: number,
	y: number,
	anchorX: number,
	anchorY: number,
	width: number,
	highlight: HudLayout.Rect,
}

local GuideTips = {}

GuideTips.Gap = 10 -- px between a tip and the region it points at
GuideTips.MaxWidth = 340
GuideTips.CompactMaxWidth = 280

function GuideTips.new(): Guide
	return { known = false, tipsOn = false, seen = {}, current = nil, shownRound = 0 }
end

-- The player's guide state from a progress update (ProgressView.guide). Seen tips are only ever added: one marked
-- here a moment ago may not have reached the server yet.
function GuideTips.applyView(guide: Guide, view: { tipsOn: boolean, seen: { string }, done: boolean }?)
	if type(view) ~= "table" then
		return
	end
	guide.known = true
	guide.tipsOn = view.tipsOn == true
	for _, id in view.seen do
		guide.seen[id] = true
	end
	if not guide.tipsOn and not (guide.current and GuideConfig.ById[guide.current].late) then
		guide.current = nil
	end
end

-- What the tips need from the battle: the HUD's view, the snapshot it shows, and whether a round is playing (the
-- planning snapshot stays on screen until it has played: BattleState.isPlaying).
function GuideTips.context(view: BattleState.View?, snapshot: CombatTypes.BattleSnapshot?, playing: boolean?): Context
	local ctx: Context = {
		visible = false,
		planning = false,
		round = 0,
		guided = false,
		players = 0,
		picked = false,
		cards = 0,
		cardsLocked = true,
		teamUps = false,
		enemyPlans = false,
		finite = false,
		wand = false,
	}
	if not view or not view.visible or not snapshot then
		return ctx
	end
	ctx.visible = view.banner == nil
	ctx.planning = snapshot.phase == "Planning" and not playing
	ctx.round = snapshot.round
	for _, p in snapshot.participants do
		if p.kind == "Player" then
			ctx.players += 1
		elseif p.enemyKind == GuideConfig.Encounter then
			ctx.guided = true
		end
	end
	ctx.cards = #view.cards
	ctx.cardsLocked = view.cardsLocked
	ctx.finite = view.deck ~= nil
	ctx.wand = view.wand ~= nil
	for _, card in view.cards do
		ctx.picked = ctx.picked or card.selected
		ctx.teamUps = ctx.teamUps or (card.face ~= nil and #card.face.teamUps > 0)
	end
	for _, row in view.enemies do
		ctx.enemyPlans = ctx.enemyPlans or (row.intent ~= nil and not row.defeated)
	end
	return ctx
end

-- Whether a tip matters right now.
function GuideTips.applies(tipId: string, ctx: Context): boolean
	if not ctx.visible then
		return false
	end
	local choosing = ctx.planning and not ctx.cardsLocked and not ctx.picked
	if tipId == "welcome" then
		return ctx.guided and ctx.round == 1 and choosing
	elseif tipId == "hand" then
		return choosing and ctx.cards > 0
	elseif tipId == "target" then
		return ctx.planning and ctx.picked
	elseif tipId == "energy" then
		return choosing and ctx.round >= 2
	elseif tipId == "plans" then
		-- The guided battle waits for its charged blow (round 3) so the tip has something worth pointing at.
		return choosing and ctx.enemyPlans and (ctx.round >= 3 or not ctx.guided)
	elseif tipId == "teamups" then
		return choosing and ctx.players >= 2 and ctx.teamUps
	elseif tipId == "deck_finite" then -- P17
		return choosing and ctx.finite
	elseif tipId == "deck_discard" then
		return ctx.planning and ctx.finite and ctx.picked
	elseif tipId == "wand" then
		return choosing and ctx.wand
	end
	return false
end

local function markSeen(guide: Guide, id: string, newly: { string })
	if not guide.seen[id] then
		guide.seen[id] = true
		table.insert(newly, id)
	end
end

-- Moves the guide on for this frame. Returns the tip to show (or nil) and the tips that became seen just now (for
-- the server: SeenTip requests).
function GuideTips.step(guide: Guide, ctx: Context): (GuideConfig.Tip?, { string })
	local newly: { string } = {}
	if not guide.known then
		return nil, newly
	end
	if ctx.picked and guide.tipsOn then -- picking a card is what the welcome and the hand tip lead to
		markSeen(guide, "welcome", newly)
		markSeen(guide, "hand", newly)
	end
	local current = guide.current
	if current and (guide.seen[current] or ctx.round ~= guide.shownRound or not GuideTips.applies(current, ctx)) then
		markSeen(guide, current, newly)
		guide.current = nil
	end
	if not guide.current then
		for _, tip in GuideConfig.Tips do
			if not guide.seen[tip.id] and (guide.tipsOn or tip.late) and GuideTips.applies(tip.id, ctx) then
				guide.current = tip.id
				guide.shownRound = ctx.round
				break
			end
		end
	end
	return if guide.current then GuideConfig.ById[guide.current] else nil, newly
end

-- "Got it": the tip on screen is seen. Returns its id (for the server), or nil if none was showing.
function GuideTips.dismiss(guide: Guide): string?
	local id = guide.current
	if id then
		guide.seen[id] = true
		guide.current = nil
	end
	return id
end

-- "Skip tips": none show again (the server is told with SkipGuide).
function GuideTips.skip(guide: Guide)
	guide.tipsOn = false
	guide.current = nil
	for _, tip in GuideConfig.Tips do
		if not tip.late then -- P17
			guide.seen[tip.id] = true
		end
	end
end

-- Where a tip pointing at `anchor` goes on a screen of `screenW` x `screenH` laid out as `layout`. `myRow`: the
-- index of the player's own row in the party panel. It never covers the region it points at, and stays on screen.
function GuideTips.place(
	layout: HudLayout.Layout,
	anchor: GuideConfig.Anchor,
	screenW: number,
	screenH: number,
	myRow: number?
): Placement
	local gap = GuideTips.Gap
	local width = math.min(if layout.compact then GuideTips.CompactMaxWidth else GuideTips.MaxWidth, screenW - 2 * gap)
	local placement: Placement
	if anchor == "Hand" then
		local hand = layout.hand
		placement = {
			x = hand.x + hand.w / 2,
			y = hand.y - gap,
			anchorX = 0.5,
			anchorY = 1,
			width = width,
			highlight = hand,
		}
	elseif anchor == "MyRow" then
		local row = layout.partyRows[myRow or 1] or layout.party
		placement = {
			x = row.x + row.w + gap,
			y = row.y,
			anchorX = 0,
			anchorY = 0,
			width = width,
			highlight = row,
		}
	elseif anchor == "Deck" or anchor == "Wand" then -- P17: above the control, right edges together
		local control = if anchor == "Deck" then layout.deck else layout.wand
		placement = {
			x = control.x + control.w,
			y = control.y - gap,
			anchorX = 1,
			anchorY = 1,
			width = width,
			highlight = control,
		}
	elseif anchor == "Enemies" then
		local enemy = layout.enemy
		placement = {
			x = enemy.x - gap,
			y = enemy.y,
			anchorX = 1,
			anchorY = 0,
			width = width,
			highlight = enemy,
		}
	else
		local top = layout.topBar
		placement = {
			x = top.x + top.w / 2,
			y = top.y + top.h + gap,
			anchorX = 0.5,
			anchorY = 0,
			width = width,
			highlight = top,
		}
	end
	-- Keep the whole width on screen (its height grows with its text; the anchors above keep it off the region).
	local left = placement.x - placement.anchorX * width
	local shift = math.max(gap - left, 0) - math.max(left + width - (screenW - gap), 0)
	placement.x = math.floor(placement.x + shift)
	placement.y = math.floor(math.clamp(placement.y, gap, screenH - gap))
	return placement
end

return table.freeze(GuideTips)
