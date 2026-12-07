--!strict
-- Client battle state (U10). Owner: U. Pure logic, no Instances: keeps the latest server state, handles card and
-- target selection, and turns it all into a view model that BattleHud draws. It never decides outcomes: it only
-- shows server messages and builds requests for the server to accept or refuse.

local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type BattleSnapshot = CombatTypes.BattleSnapshot
type PrivateHandSnapshot = CombatTypes.PrivateHandSnapshot
type PresentationBatch = CombatTypes.PresentationBatch
type ParticipantPublic = CombatTypes.ParticipantPublic
type ClientRequest = CombatTypes.ClientRequest

export type State = {
	snapshot: BattleSnapshot?,
	hand: PrivateHandSnapshot?,
	myId: string?,
	selectedCardId: string?,
	submitted: boolean, -- request sent this round, waiting for the server
	rematchRequested: boolean,
	leaving: boolean, -- Leave sent: waiting for the server to close the battle for us
	notice: string?, -- short message for the hint line (refusals, "needs energy")
	noticeUntil: number,
	sentCardId: string?, -- the card in the last Cast request, shaken if the server refuses it (U22)
	shakeCardId: string?,
	shakeUntil: number,
	log: { string },
	closed: boolean, -- battle cleaned up: hide the HUD
}

export type RowView = {
	id: string,
	name: string,
	isMe: boolean,
	health: number,
	maxHealth: number,
	healthFraction: number,
	healthText: string,
	shield: number,
	burnTurns: number, -- most turns left on any burn, 0 = not burning
	frozen: boolean, -- G29: loses (or will lose) its turn to a freeze
	charm: number, -- G29: percent more on its next damaging spell, 0 = none
	weakness: number, -- G29: percent less on its next damaging spell, 0 = none
	weakTo: string?, -- G29: enemies: the schools it takes extra damage from, e.g. "Glacier, Tempest"
	energy: number,
	ready: boolean,
	connected: boolean,
	defeated: boolean,
	targetable: boolean,
}

export type CardView = {
	cardId: string,
	name: string,
	description: string,
	school: string,
	cost: number,
	playable: boolean,
	selected: boolean,
	shaking: boolean, -- refused or unaffordable just now: the HUD shakes it (U22)
}

export type View = {
	visible: boolean,
	roundText: string,
	phaseText: string,
	secondsLeft: number?,
	urgency: "Normal" | "Warning" | "Critical",
	party: { RowView },
	enemies: { RowView },
	cards: { CardView },
	cardsLocked: boolean,
	passEnabled: boolean,
	hint: string,
	log: { string },
	banner: { outcome: CombatTypes.Outcome, rematchText: string, rematchEnabled: boolean, leaveEnabled: boolean }?,
}

local BattleState = {}

BattleState.LogLines = 4
BattleState.NoticeSeconds = 3
BattleState.ShakeSeconds = 0.4 -- a refused or unaffordable card shakes this long (U22)

local REJECT_TEXT: { [string]: string } = {
	NotEnoughEnergy = "Not enough energy for that spell",
	NotInHand = "That card isn't in your hand any more",
	BadTarget = "That target can't be chosen",
	AlreadyActed = "You've already acted this round",
	WrongRound = "Too late: the round moved on",
	WrongPhase = "You can't do that right now",
	Defeated = "You've been defeated this battle",
	RateLimited = "Slow down a little",
}

function BattleState.new(): State
	return {
		snapshot = nil,
		hand = nil,
		myId = nil,
		selectedCardId = nil,
		submitted = false,
		rematchRequested = false,
		leaving = false,
		notice = nil,
		noticeUntil = 0,
		sentCardId = nil,
		shakeCardId = nil,
		shakeUntil = 0,
		log = {},
		closed = false,
	}
end

local function setNotice(state: State, text: string, now: number)
	state.notice = text
	state.noticeUntil = now + BattleState.NoticeSeconds
end

local function shake(state: State, cardId: string?, now: number)
	state.shakeCardId = cardId
	state.shakeUntil = now + BattleState.ShakeSeconds
end

local function participant(state: State, id: string?): ParticipantPublic?
	local snapshot = state.snapshot
	if not snapshot or not id then
		return nil
	end
	for _, p in snapshot.participants do
		if p.id == id then
			return p
		end
	end
	return nil
end

local function nameOf(state: State, id: string?): string
	local p = participant(state, id)
	if not p then
		return "?"
	end
	return if p.id == state.myId then "You" else p.displayName
end

local function spellName(spellId: string?): string
	local spell = spellId and SpellConfig.get(spellId)
	return if spell then spell.displayName else "a spell"
end

-- Incoming messages -------------------------------------------------------------------------------------------

function BattleState.applySnapshot(state: State, snapshot: BattleSnapshot)
	local current = state.snapshot
	if current and current.battleId == snapshot.battleId and snapshot.seq <= current.seq then
		return -- stale
	end
	if not current or current.battleId ~= snapshot.battleId then
		-- A new battle: start clean, keeping a hand that already arrived for it.
		local hand = state.hand
		local keepHand = hand ~= nil and hand.battleId == snapshot.battleId
		state.hand = if keepHand then hand else nil
		state.myId = if keepHand and hand then hand.participantId else nil
		state.selectedCardId = nil
		state.submitted = false
		state.rematchRequested = false
		state.leaving = false
		state.notice = nil
		state.noticeUntil = 0
		state.log = {}
	elseif current.round ~= snapshot.round or current.phase ~= snapshot.phase then
		state.selectedCardId = nil
		state.submitted = false
		if snapshot.phase ~= "Finished" then
			state.rematchRequested = false
		end
	end
	state.snapshot = snapshot
	state.closed = snapshot.phase == "Cleanup"
end

function BattleState.applyHand(state: State, hand: PrivateHandSnapshot)
	local current = state.hand
	if current and current.battleId == hand.battleId and hand.seq <= current.seq then
		return
	end
	state.hand = hand
	state.myId = hand.participantId
	if state.selectedCardId then
		local stillHeld = false
		for _, card in hand.cards do
			stillHeld = stillHeld or card.cardId == state.selectedCardId
		end
		if not stillHeld then
			state.selectedCardId = nil
		end
	end
end

local function possessive(name: string): string
	return if name == "You" then "Your" else `{name}'s`
end

-- One readable line per event worth showing; nil for events that need no text.
function BattleState.describe(state: State, event: CombatTypes.PresentationEvent): string?
	local e = event :: any
	if e.kind == "SpellCast" then
		return `{nameOf(state, e.casterId)} cast {spellName(e.spellId)}`
	elseif e.kind == "Damage" then
		local blocked = if e.absorbed > 0 then ` ({e.absorbed} blocked)` else ""
		local source = if e.spellId then "" else " from burning"
		return `{nameOf(state, e.targetId)} took {e.amount} damage{source}{blocked}`
	elseif e.kind == "ShieldGained" then
		return `{nameOf(state, e.targetId)} gained a {e.amount} shield`
	elseif e.kind == "Healed" then
		return `{nameOf(state, e.targetId)} healed {e.amount}`
	elseif e.kind == "StatusApplied" then
		local who = nameOf(state, e.targetId)
		if e.status == "Freeze" then
			return if e.turns == 0 then `{who} shrugs off the frost` else `{who} is frozen and will lose its next turn`
		elseif e.status == "Charm" then
			return `{possessive(who)} next spell deals {e.amount}% more`
		elseif e.status == "Weakness" then
			return `{possessive(who)} next spell deals {e.amount}% less`
		end
		return `{who} is burning`
	elseif e.kind == "StatusTick" and e.status == "Freeze" then
		return `{nameOf(state, e.targetId)} is frozen and loses the turn`
	elseif e.kind == "Passed" then
		return `{nameOf(state, e.participantId)} passed`
	elseif e.kind == "Defeated" then
		return `{nameOf(state, e.participantId)} fell`
	elseif e.kind == "BattleEnded" then
		return if e.outcome == "Victory" then "Victory!" else "Defeat"
	end
	return nil
end

function BattleState.applyPresentation(state: State, batch: PresentationBatch)
	for _, event in batch.events do
		local line = BattleState.describe(state, event)
		if line then
			table.insert(state.log, line)
			while #state.log > BattleState.LogLines do
				table.remove(state.log, 1)
			end
		end
	end
end

function BattleState.applyRejection(state: State, notice: CombatTypes.RejectionNotice, now: number)
	state.submitted = false
	state.rematchRequested = false
	setNotice(state, REJECT_TEXT[notice.reason] or "The server refused that", now)
	shake(state, state.sentCardId, now)
	state.sentCardId = nil
end

-- Player input --------------------------------------------------------------------------------------------------

local function me(state: State): ParticipantPublic?
	return participant(state, state.myId)
end

function BattleState.canAct(state: State): boolean
	local snapshot, mine = state.snapshot, me(state)
	return snapshot ~= nil
		and snapshot.phase == "Planning"
		and mine ~= nil
		and mine.health > 0
		and not mine.hasActed
		and not state.submitted
end

local function selectedSpell(state: State): SpellConfig.Spell?
	local hand = state.hand
	if not hand or not state.selectedCardId then
		return nil
	end
	for _, card in hand.cards do
		if card.cardId == state.selectedCardId then
			return SpellConfig.get(card.spellId)
		end
	end
	return nil
end

-- Ids of everyone the selected card may target.
function BattleState.validTargets(state: State): { [string]: boolean }
	local result = {}
	local spell, mine, snapshot = selectedSpell(state), me(state), state.snapshot
	if not spell or not mine or not snapshot then
		return result
	end
	for _, p in snapshot.participants do
		if p.health > 0 then
			local ally = p.team == mine.team
			if (spell.targeting == "SingleAlly" or spell.targeting == "AllAllies") == ally then
				result[p.id] = true
			end
		end
	end
	return result
end

local function castRequest(state: State, targetId: string): ClientRequest?
	local snapshot = state.snapshot
	local cardId = state.selectedCardId
	if not snapshot or not cardId then
		return nil
	end
	state.submitted = true
	state.sentCardId = cardId
	return { kind = "Cast", battleId = snapshot.battleId, round = snapshot.round, cardId = cardId, targetId = targetId }
end

-- Tap a card: select it, deselect it, or (for all-enemy spells) cast it on a second tap.
function BattleState.tapCard(state: State, cardId: string, now: number): ClientRequest?
	if not BattleState.canAct(state) then
		return nil
	end
	local hand = state.hand :: PrivateHandSnapshot
	local card
	for _, c in hand.cards do
		if c.cardId == cardId then
			card = c
		end
	end
	if not card then
		return nil
	end
	if not card.playable then
		setNotice(state, `Needs {card.energyCost} energy`, now)
		shake(state, cardId, now)
		return nil
	end
	if state.selectedCardId ~= cardId then
		state.selectedCardId = cardId
		return nil
	end
	local spell = SpellConfig.get(card.spellId)
	if spell and (spell.targeting == "AllEnemies" or spell.targeting == "AllAllies") then
		for id in BattleState.validTargets(state) do
			return castRequest(state, id)
		end
	end
	state.selectedCardId = nil -- second tap on a single-target card: deselect
	return nil
end

function BattleState.tapTarget(state: State, participantId: string): ClientRequest?
	if not BattleState.canAct(state) or not BattleState.validTargets(state)[participantId] then
		return nil
	end
	return castRequest(state, participantId)
end

function BattleState.pass(state: State): ClientRequest?
	local snapshot = state.snapshot
	if not snapshot or not BattleState.canAct(state) then
		return nil
	end
	state.submitted = true
	state.selectedCardId = nil
	return { kind = "Pass", battleId = snapshot.battleId, round = snapshot.round }
end

function BattleState.rematch(state: State): ClientRequest?
	local snapshot = state.snapshot
	if not snapshot or snapshot.phase ~= "Finished" or state.rematchRequested then
		return nil
	end
	state.rematchRequested = true
	return { kind = "Rematch", battleId = snapshot.battleId }
end

-- Leave the arena after the fight instead of waiting for a rematch (T21).
function BattleState.leave(state: State): ClientRequest?
	local snapshot = state.snapshot
	if not snapshot or snapshot.phase ~= "Finished" or state.leaving then
		return nil
	end
	state.leaving = true
	return { kind = "Leave", battleId = snapshot.battleId }
end

-- View --------------------------------------------------------------------------------------------------------------

local function rowView(state: State, p: ParticipantPublic, targets: { [string]: boolean }): RowView
	local shield, burnTurns = 0, 0
	local frozen, charm, weakness = false, 0, 0
	for _, status in p.statuses do
		if status.kind == "Shield" then
			shield += status.amount
		elseif status.kind == "Burn" then
			burnTurns = math.max(burnTurns, status.turnsLeft or 1)
		elseif status.kind == "Freeze" then
			frozen = true
		elseif status.kind == "Charm" then
			charm = math.max(charm, status.amount)
		elseif status.kind == "Weakness" then
			weakness = math.max(weakness, status.amount)
		end
	end
	-- G29: an enemy's school strengths, so players can pick the right spells.
	local weakTo = {}
	local kind = p.enemyKind and BattleRules.Enemies[p.enemyKind] or (p.kind == "Enemy" and BattleRules.Enemy or nil)
	if kind and kind.SchoolDamage then
		for school, percent in kind.SchoolDamage do
			if percent > 0 then
				table.insert(weakTo, school)
			end
		end
		table.sort(weakTo)
	end
	return {
		id = p.id,
		name = if p.id == state.myId then `{p.displayName} (you)` else p.displayName,
		isMe = p.id == state.myId,
		health = p.health,
		maxHealth = p.maxHealth,
		healthFraction = if p.maxHealth > 0 then math.clamp(p.health / p.maxHealth, 0, 1) else 0,
		healthText = `{p.health} / {p.maxHealth}`,
		shield = shield,
		burnTurns = burnTurns,
		frozen = frozen,
		charm = charm,
		weakness = weakness,
		weakTo = if #weakTo > 0 then table.concat(weakTo, ", ") else nil,
		energy = p.energy,
		ready = p.hasActed,
		connected = p.connected,
		defeated = p.health <= 0,
		targetable = targets[p.id] == true,
	}
end

local function waitingFor(state: State): string
	local snapshot = state.snapshot :: BattleSnapshot
	local names = {}
	for _, p in snapshot.participants do
		if p.kind == "Player" and p.health > 0 and p.connected and not p.hasActed and p.id ~= state.myId then
			table.insert(names, p.displayName)
		end
	end
	return if #names > 0 then `Waiting for {table.concat(names, ", ")}...` else "Waiting for the round to resolve..."
end

function BattleState.view(state: State, now: number): View
	local snapshot = state.snapshot
	local targets = BattleState.validTargets(state)
	local view: View = {
		visible = snapshot ~= nil and not state.closed,
		roundText = "",
		phaseText = "",
		secondsLeft = nil,
		urgency = "Normal",
		party = {},
		enemies = {},
		cards = {},
		cardsLocked = not BattleState.canAct(state),
		passEnabled = BattleState.canAct(state),
		hint = "",
		log = table.clone(state.log),
		banner = nil,
	}
	if not snapshot then
		return view
	end

	view.roundText = `Round {snapshot.round}`
	view.phaseText = if snapshot.phase == "Planning"
		then "Choose your spell"
		elseif snapshot.phase == "Finished" then "Battle over"
		else "Resolving"
	local deadline = snapshot.phaseDeadline
	if deadline and snapshot.phase == "Planning" then
		local left = math.max(0, math.ceil(deadline - now))
		view.secondsLeft = left
		view.urgency = if left <= 5 then "Critical" elseif left <= 10 then "Warning" else "Normal"
	end

	for _, p in snapshot.participants do
		table.insert(if p.team == "Players" then view.party else view.enemies, rowView(state, p, targets))
	end

	local hand = state.hand
	if hand and hand.battleId == snapshot.battleId then
		for _, card in hand.cards do
			local spell = SpellConfig.get(card.spellId)
			table.insert(view.cards, {
				cardId = card.cardId,
				name = if spell then spell.displayName else card.spellId,
				description = if spell then spell.description else "",
				school = if spell then spell.school else "",
				cost = card.energyCost,
				playable = card.playable,
				selected = card.cardId == state.selectedCardId,
				shaking = card.cardId == state.shakeCardId and now < state.shakeUntil,
			})
		end
	end

	if snapshot.phase == "Finished" and snapshot.outcome then
		view.banner = {
			outcome = snapshot.outcome,
			rematchText = if state.rematchRequested then "Waiting for the others..." else "Rematch",
			rematchEnabled = not state.rematchRequested and not state.leaving,
			leaveEnabled = not state.leaving,
		}
	end

	-- Hint line, most important first.
	local mine = me(state)
	local spell = selectedSpell(state)
	if state.notice and now < state.noticeUntil then
		view.hint = state.notice
	elseif snapshot.phase == "Finished" then
		view.hint = if snapshot.outcome == "Victory" then "Victory!" else "Defeat. Try more attack spells in your deck."
	elseif snapshot.phase ~= "Planning" then
		view.hint = "Spells are resolving..."
	elseif mine and mine.health <= 0 then
		view.hint = "You were defeated. Your team fights on."
	elseif state.submitted or (mine and mine.hasActed) then
		view.hint = waitingFor(state)
	elseif spell and spell.targeting == "AllEnemies" then
		view.hint = `Tap {spell.displayName} again to cast it at every enemy`
	elseif spell and spell.targeting == "AllAllies" then
		view.hint = `Tap {spell.displayName} again to cast it on your whole team`
	elseif spell then
		view.hint = `Choose a target for {spell.displayName}`
	else
		view.hint = "Pick a card, or Pass"
	end
	return view
end

return table.freeze(BattleState)
