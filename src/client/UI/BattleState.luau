--!strict
-- Client battle state (U10). Owner: U. Pure logic, no Instances: keeps the latest server state, handles card and
-- target selection, and turns it all into a view model that BattleHud draws. It never decides outcomes: it only
-- shows server messages and builds requests for the server to accept or refuse.
--
-- Playback (U23): the server sends a round's events and then its new state at once, but the arena takes a few
-- seconds to show them. So while a round plays, the screen keeps the state from before the round and applies each
-- event when its effect lands (EffectPlan's landing times): health drops when the bolt hits, not when the card is
-- played. Log lines appear at the same moments. Snapshots and hands that arrive meanwhile wait until the round has
-- been shown. Batches play one after another.

local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")
local ReactionConfig = require("@game/ReplicatedStorage/Shared/Spells/ReactionConfig")
local ReactionHints = require("./ReactionHints")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SpellDetails = require("@game/ReplicatedStorage/Shared/Spells/SpellDetails")
local SpellSpeed = require("@game/ReplicatedStorage/Shared/Spells/SpellSpeed")
local StatusArt = require("@game/ReplicatedStorage/Shared/Art/StatusArt")
local StatusChips = require("./StatusChips")
local TelegraphArt = require("@game/ReplicatedStorage/Shared/Art/TelegraphArt")

type BattleSnapshot = CombatTypes.BattleSnapshot
type PrivateHandSnapshot = CombatTypes.PrivateHandSnapshot
type PresentationBatch = CombatTypes.PresentationBatch
type PresentationEvent = CombatTypes.PresentationEvent
type ParticipantPublic = CombatTypes.ParticipantPublic
type ClientRequest = CombatTypes.ClientRequest

-- P8c: what one player did this battle (from the events as they land).
export type Tally = {
	damage: number, -- spell, burn-free damage to enemies (shields included)
	healing: number,
	shielding: number,
	spells: number,
	teamUps: number,
	biggestHit: number,
}

-- U23: a batch being shown, with the moment (same clock as `now`) each event lands.
type Playing = { battleId: string, events: { PresentationEvent }, landsAt: { number } }

export type State = {
	-- U23 playback. `snapshot` is what the screen shows; newer server state waits in `pending*` until `playbackEnd`.
	playing: { Playing },
	playbackEnd: number,
	pendingSnapshot: BattleSnapshot?,
	pendingHand: PrivateHandSnapshot?,
	pendingLog: { { at: number, event: PresentationEvent } },
	reduceMotion: boolean, -- the player's "reduce motion" setting: rounds play faster (A29 runes)
	snapshot: BattleSnapshot?,
	hand: PrivateHandSnapshot?,
	myId: string?,
	selectedCardId: string?,
	hoverCardId: string?, -- P8a: desktop: the card under the mouse (it grows to show its details: P8a2)
	hoverRowId: string?, -- P8b: desktop: the panel row under the mouse (that fighter's details show)
	holdRowId: string?, -- P8b: the panel row held down by touch
	holdCardId: string?, -- P8f: the card held down by touch (shows its details)
	submitted: boolean, -- request sent this round, waiting for the server
	deckOpen: boolean, -- P15: the deck list is shown (finite decks)
	endReason: string?, -- P15: why the last battle ended, if not a knockout (BattleEnded reason)
	rematchRequested: boolean,
	leaving: boolean, -- Leave sent: waiting for the server to close the battle for us
	notice: string?, -- short message for the hint line (refusals, "needs energy")
	noticeUntil: number,
	sentCardId: string?, -- the card in the last Cast request, shaken if the server refuses it (U22)
	shakeCardId: string?,
	shakeUntil: number,
	log: { string },
	history: { string }, -- P8c: every log line this battle (up to BattleState.HistoryLines), for the full log
	logOpen: boolean, -- P8c: the full log is showing
	tallies: { [string]: Tally }, -- P8c: per player, reset when a battle or rematch starts
	lastCasterId: string?, -- P8c: who cast the spell whose events are landing (shields name no caster)
	closed: boolean, -- battle cleaned up: hide the HUD
	-- A batch 7: team-up and boss phase callouts, each shown in turn from the moment its event lands.
	callouts: { { callout: TelegraphArt.Callout, from: number } },
	reactions: any, -- P10p: the reaction hints worked out for this planning moment (reactionsFor)
	myUserId: number?, -- P12: this player's UserId (set by the client), to know a seal held for them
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
	burnDamage: number, -- P8b: damage all its burns deal each round
	burnStacks: number, -- A batch 6: how many burns are on it
	isEnemy: boolean, -- P8b
	frozen: boolean, -- G29: loses (or will lose) its turn to a freeze
	frozenTurns: number, -- A batch 6: turns the freeze still takes
	stunned: boolean, -- G43 (A batch 6): its spell this round will fizzle (shown while the round plays)
	charm: number, -- G29: percent more on its next damaging spell, 0 = none
	weakness: number, -- G29: percent less on its next damaging spell, 0 = none
	mark: number, -- G36: percent more on the next spell damage it takes, 0 = none
	taunting: boolean, -- G37: enemies must aim single-target spells at it
	tauntTurns: number, -- A batch 6: rounds the taunt holds
	reflect: number, -- G38: damage it can still send back, 0 = none
	regenTurns: number, -- G41: rounds of healing left, 0 = none
	bondTurns: number, -- P5: rounds a Life Bond holds on it, 0 = none
	focusedTurns: number, -- P14: rounds Focused holds on it, 0 = none
	vitality: number, -- P5: Verdant charges, 0 = none
	momentum: number, -- P6: Zephyr charges, 0 = none
	ward: string?, -- P6: "Veiled" or "Deflecting" (and rounds), e.g. "Veiled (2)"
	wardTurns: number, -- A batch 6: rounds the ward holds
	guard: number, -- P9: a Colossus guarding: percent less damage this round, 0 = not guarding
	storm: string?, -- P9: its storm, e.g. "4/6"
	vulnerable: number, -- P9: percent more damage it takes (and it can't act), 0 = none
	vulnerableTurns: number, -- A batch 6: rounds it stays open
	haste: number, -- G42: initiative it acts sooner by, 0 = none (A batch 6: its own chip, apart from damage boosts)
	hasteTurns: number,
	delay: number, -- G42: initiative it acts later by, 0 = none
	delayTurns: number,
	weakTo: string?, -- G29: enemies: the schools it takes extra damage from, e.g. "Glacier, Tempest"
	-- P9: enemies: what it will do this round (telegraphs) or a charge winding up, e.g. "Next: Frost Lance at you"
	intent: string?,
	intentDanger: boolean, -- P9: a charged attack goes off this round (the HUD can make it stand out)
	intentKind: string?, -- A batch 7: what the first plan will do (TelegraphArt.Intent), for the chip's icon
	energy: number,
	ready: boolean,
	connected: boolean,
	defeated: boolean,
	targetable: boolean,
	-- P10p: reactions. On a target row while a card is chosen: what the spell would set off on it (chip words, and
	-- whether it is Ready now, Potential (a teammate's spell first) or an Enemy reaction coming at a player). Lines for
	-- the details panel. A teammate's chosen spell (`plan`) and what it sets up for your hand.
	reaction: string?,
	reactionStatus: string?,
	reactionLines: { string },
	plan: string?,
	planLines: { string },
	burnFromEnemy: boolean, -- a player burning from an enemy: other enemies' lightning can set off Overcharge
	chips: { StatusChips.Chip }, -- P8b: its statuses as short chips, most important first
}

export type CardView = {
	cardId: string,
	spellId: string, -- P8f: the card draws itself from the spell (SpellCard)
	name: string,
	description: string,
	school: string,
	cost: number,
	playable: boolean,
	selected: boolean,
	shaking: boolean, -- refused or unaffordable just now: the HUD shakes it (U22)
	-- P8a2: the card shown grown, team-ups and all: the one under the mouse (desktop), else the selected one. At most
	-- one card, never once the battle is over.
	zoomed: boolean,
	face: SpellDetails.Face?, -- P8a2: what the card says, in short (nil for an unknown spell)
	-- P8f: its full details are shown beside it: under the mouse (desktop) or held down (touch). Never selects it.
	inspected: boolean,
	-- P10p: the reactions this card would set off now (Ready) or could (Potential), names and a line each.
	reaction: ReactionHints.CardHint?,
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
	handLowered: boolean, -- P8f: spells are playing out: the hand sinks out of the battle's way until planning
	initiative: boolean, -- P8f: the battle orders turns by initiative (card details say Fast / Slow)
	passEnabled: boolean,
	-- P15, finite decks: the selected card can be discarded now; the deck counter ("Deck 12/20 · Used 6") and how
	-- urgent it is (Low: 3 or fewer left to draw; Empty: nothing left to draw; Out: nothing left to cast).
	discardEnabled: boolean,
	-- P17: the wand (BattleRules.Wand), when the battle has it: shown, usable now, picked.
	wand: { enabled: boolean, selected: boolean }?,
	deck: { text: string, short: string, warning: "None" | "Low" | "Empty" | "Out" }?,
	hint: string,
	log: { string },
	logOpen: boolean, -- P8c
	history: { string }, -- P8c: the full log, oldest first (empty while closed)
	-- P8b: details of a fighter: the held row, else the hovered row (P8a2: cards show theirs on the card itself)
	inspect: SpellDetails.Details?,
	inspectHeld: boolean, -- P8b: it is held down (phones show the panel only then)
	banner: {
		outcome: CombatTypes.Outcome,
		rematchText: string,
		rematchEnabled: boolean,
		leaveEnabled: boolean,
		summary: { string }, -- P8c: "Won in 8 rounds", then a line per player
	}?,
	-- A batch 7: a team-up ("Team-up! Overcharge") or a boss's new phase, with how far through its time it is (0..1).
	callout: (TelegraphArt.Callout & { progress: number })?,
}

local BattleState = {}

BattleState.LogLines = 4
BattleState.HistoryLines = 200 -- P8c: the full log keeps this many lines
BattleState.NoticeSeconds = 3
BattleState.ShakeSeconds = 0.4 -- a refused or unaffordable card shakes this long (U22)
BattleState.CalloutSeconds = 1.8 -- A batch 7: how long a team-up or boss phase callout shows
BattleState.MaxCallouts = 3 -- waiting to show at once; more in one round are dropped (the log has them all)

local reactionLine: (state: any, e: any) -> string? -- P10p: below BattleState.describe's helpers

local REJECT_TEXT: { [string]: string } = {
	NotEnoughEnergy = "Not enough energy for that spell",
	NotInHand = "That card isn't in your hand any more",
	BadTarget = "That target can't be chosen",
	AlreadyActed = "You've already acted this round",
	WrongRound = "Too late: the round moved on",
	WrongPhase = "You can't do that right now",
	Defeated = "You've been defeated this battle",
	RateLimited = "Slow down a little",
	NoDiscard = "You can't discard that card now", -- P15
}

function BattleState.new(): State
	return {
		playing = {},
		playbackEnd = 0,
		pendingSnapshot = nil,
		pendingHand = nil,
		pendingLog = {},
		reduceMotion = false,
		snapshot = nil,
		hand = nil,
		myId = nil,
		selectedCardId = nil,
		hoverCardId = nil,
		hoverRowId = nil,
		holdRowId = nil,
		holdCardId = nil,
		submitted = false,
		deckOpen = false,
		endReason = nil,
		rematchRequested = false,
		leaving = false,
		notice = nil,
		noticeUntil = 0,
		sentCardId = nil,
		shakeCardId = nil,
		shakeUntil = 0,
		log = {},
		history = {},
		logOpen = false,
		tallies = {},
		lastCasterId = nil,
		closed = false,
		callouts = {},
		reactions = nil,
		myUserId = nil,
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

-- Forgets playback from any battle other than `battleId` (nil: all of it).
local function dropPlayback(state: State, battleId: string?)
	local first = state.playing[1]
	if battleId == nil or (first and first.battleId ~= battleId) then
		state.playing = {}
		state.playbackEnd = 0
		state.pendingLog = {}
	end
	if battleId == nil or (state.pendingSnapshot and state.pendingSnapshot.battleId ~= battleId) then
		state.pendingSnapshot = nil
	end
	if battleId == nil or (state.pendingHand and state.pendingHand.battleId ~= battleId) then
		state.pendingHand = nil
	end
end

-- `now` (U23): while this battle's last round is still being shown, the snapshot waits until it has been. Without
-- `now` it applies at once.
function BattleState.applySnapshot(state: State, snapshot: BattleSnapshot, now: number?)
	local current = state.snapshot
	if current and current.battleId == snapshot.battleId and snapshot.seq <= current.seq then
		return -- stale
	end
	local sameBattle = current ~= nil and current.battleId == snapshot.battleId
	if now and sameBattle and now < state.playbackEnd and snapshot.phase ~= "Cleanup" then
		local pending = state.pendingSnapshot
		if not pending or snapshot.seq > pending.seq then
			state.pendingSnapshot = snapshot
		end
		return
	end
	if snapshot.phase == "Cleanup" then
		dropPlayback(state, nil)
	else
		dropPlayback(state, snapshot.battleId)
		local pending = state.pendingSnapshot
		if pending and pending.seq <= snapshot.seq then
			state.pendingSnapshot = nil
		end
	end
	if snapshot.phase == "Planning" and snapshot.round == 1 then
		state.endReason = nil -- P15: a rematch began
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
		state.deckOpen = false -- P15
		state.endReason = nil
		state.notice = nil
		state.noticeUntil = 0
		state.log = {}
		state.history = {} -- P8c
		state.logOpen = false
		state.tallies = {}
		state.lastCasterId = nil
		state.callouts = {}
	elseif current.round ~= snapshot.round or current.phase ~= snapshot.phase then
		-- P8c: a rematch starts the numbers again; the full log keeps going with a divider.
		if current.phase == "Finished" and snapshot.phase ~= "Finished" and snapshot.phase ~= "Cleanup" then
			state.tallies = {}
			state.lastCasterId = nil
			table.insert(state.history, "— Rematch —")
		end
		state.selectedCardId = nil
		state.submitted = false
		if snapshot.phase ~= "Finished" then
			state.rematchRequested = false
		end
	end
	state.snapshot = snapshot
	state.closed = snapshot.phase == "Cleanup"
end

function BattleState.applyHand(state: State, hand: PrivateHandSnapshot, now: number?)
	local current = state.hand
	if current and current.battleId == hand.battleId and hand.seq <= current.seq then
		return
	end
	local shown = state.snapshot
	if now and now < state.playbackEnd and shown and shown.battleId == hand.battleId then
		-- U23: the next round's hand waits until this round has been shown.
		local pending = state.pendingHand
		if not pending or hand.seq > pending.seq then
			state.pendingHand = hand
		end
		return
	end
	state.hand = hand
	state.myId = hand.participantId
	if state.selectedCardId and state.selectedCardId ~= BattleRules.Wand.CardId then
		local stillHeld = false
		for _, card in hand.cards do
			stillHeld = stillHeld or card.cardId == state.selectedCardId
		end
		if not stillHeld then
			state.selectedCardId = nil
		end
	end
end

-- P9: a name as the object of a sentence ("at you").
-- G42: "Hollow Sentinel ▸ You ▸ Ava" for an initiative order.
local function orderText(state: State, slots: { CombatTypes.TurnSlot }): string
	local names = {}
	for _, slot in slots do
		table.insert(names, nameOf(state, slot.participantId))
	end
	return table.concat(names, " » ") -- P10l: » (iPhones drew ▸ as a box)
end

local function targetName(state: State, id: string?): string
	local name = nameOf(state, id)
	return if name == "You" then "you" else name
end

local function possessive(name: string): string
	return if name == "You" then "Your" else `{name}'s`
end

-- P10p: whether a participant is an enemy (for reaction damage in the log).
local function fromEnemy(state: State, id: string?): boolean
	local p = participant(state, id)
	return p ~= nil and p.kind == "Enemy"
end

-- What each reaction looks like in words (P10p: after who set it off and with whom).
local REACTION_FLAVOR: { [string]: (state: State, e: any) -> string } = {
	ThermalShatter = function(state, e)
		return `frost shatters {possessive(nameOf(state, e.targetId))} flames` -- G40
	end,
	Overcharge = function(state, e)
		return `lightning flares through {possessive(nameOf(state, e.targetId))} flames` -- P7
	end,
	Stormguard = function(state, e)
		return `{possessive(nameOf(state, e.targetId))} ice shield charges the storm (+{ReactionConfig.ById.Stormguard.percent}%)`
	end,
	LivingBastion = function(state, e)
		return `life thickens {possessive(nameOf(state, e.targetId))} ice`
	end,
	Wildfire = function(state, e)
		return `wind fans {possessive(nameOf(state, e.targetId))} flames (+{ReactionConfig.ById.Wildfire.percent}%)`
	end,
	Thunderstorm = function(state, e)
		return `lightning arcs from {nameOf(state, e.targetId)} through the wind`
	end,
	SecondWind = function(state, e)
		return `{possessive(nameOf(state, e.targetId))} momentum lifts the heal (+{ReactionConfig.ById.SecondWind.percent}%)`
	end,
}

-- P10p: a reaction in the log, named for what it is: "Team-up! Overcharge (Ana + Bo): ...", "Elemental! Thermal
-- Shatter: ...", "Enemy reaction! Overcharge from Thornling: ...".
function reactionLine(state: State, e: any): string?
	local entry = ReactionConfig.ById[e.reaction]
	local flavor = REACTION_FLAVOR[e.reaction]
	if not entry or not flavor then
		return nil
	end
	local name = entry.displayName
	local head
	if e.category == "Enemy" then
		head = `Enemy reaction! {name} from {nameOf(state, e.sourceId)}`
	elseif e.category == "Solo" then
		head = `Elemental! {name}`
	elseif e.category == "TeamUp" and e.partners then
		local who = { nameOf(state, e.sourceId) }
		for _, id in e.partners do
			table.insert(who, nameOf(state, id))
		end
		head = `Team-up! {name} ({table.concat(who, " + ")})`
	else
		-- Before P10p servers sent no category: the old line.
		local words = flavor(state, e)
		return `{name}! {string.upper(string.sub(words, 1, 1))}{string.sub(words, 2)}`
	end
	local words = string.gsub(flavor(state, e), "^Your ", "your ")
	words = string.gsub(words, " Your ", " your ")
	return `{head}: {words}`
end

-- P12: whether this player holds a seal in the battle shown, waiting for the next round to join.
function BattleState.joining(state: State): boolean
	local snapshot = state.snapshot
	for _, join in (snapshot and snapshot.joining) or {} do
		if state.myUserId ~= nil and join.userId == state.myUserId then
			return true
		end
	end
	return false
end

-- One readable line per event worth showing; nil for events that need no text.
function BattleState.describe(state: State, event: CombatTypes.PresentationEvent): string?
	local e = event :: any
	if e.kind == "SpellCast" then
		return `{nameOf(state, e.casterId)} cast {spellName(e.spellId)}`
	elseif e.kind == "Damage" then
		local blocked = if e.absorbed > 0 then ` ({e.absorbed} blocked)` else ""
		local source = if e.spellId
			then ""
			elseif e.reaction then ` ({ReactionConfig.ById[e.reaction].displayName}{if fromEnemy(
					state,
					e.sourceId
				)
				then ", enemy reaction"
				else ""})`
			elseif e.sourceId then " (reflected)"
			else " from burning" -- G38, G40
		return `{nameOf(state, e.targetId)} took {e.amount} damage{source}{blocked}`
	elseif e.kind == "ShieldGained" then
		return `{nameOf(state, e.targetId)} gained a {e.amount} shield`
	elseif e.kind == "Healed" then
		return `{nameOf(state, e.targetId)} healed {e.amount}`
	elseif e.kind == "StatusApplied" then
		local who = nameOf(state, e.targetId)
		if e.status == "Hasted" then
			return `{who} {if who == "You" then "speed" else "speeds"} up: acts sooner for {e.turns} rounds` -- G42
		elseif e.status == "Delayed" then
			return `{who} {if who == "You" then "are" else "is"} slowed: acts later for {e.turns} rounds` -- G42
		elseif e.status == "Vulnerable" then
			return `{who} is spent and Vulnerable: +{e.amount}% damage, and it can't act` -- P9
		elseif e.status == "Freeze" then
			return if e.turns == 0 then `{who} shrugs off the frost` else `{who} is frozen and will lose its next turn`
		elseif e.status == "Charm" then
			return `{possessive(who)} next spell deals {e.amount}% more`
		elseif e.status == "Weakness" then
			return `{possessive(who)} next spell deals {e.amount}% less`
		elseif e.status == "Mark" then
			return `{who} is marked: the next spell to hit it deals {e.amount}% more`
		elseif e.status == "Taunt" then
			return if who == "You" then "You draw the enemies' attacks" else `{who} draws the enemies' attacks`
		elseif e.status == "Interrupt" then
			if e.turns == 0 then
				return if who == "You" then "You shrug off the stun" else `{who} shrugs off the stun`
			end
			return if who == "You"
				then "You are stunned: your spell this round fizzles" -- P14
				else `{who} is stunned: its next spell this round fizzles` -- G43
		elseif e.status == "Regen" then
			return `{who} {if who == "You" then "glow" else "glows"} warmly: {e.amount} healing a round for {e.turns} rounds` -- G41
		elseif e.status == "Bond" then
			return `{possessive(who)} life is bound to an ally: {e.amount}% of the spell damage on it is shared for {e.turns} rounds` -- P5
		elseif e.status == "Vitality" then
			return `{who} {if who == "You" then "have" else "has"} {e.amount} Vitality` -- P5
		elseif e.status == "Focused" then
			return `{who} {if who == "You" then "are" else "is"} focused: the next interrupt is shrugged off` -- P14
		elseif e.status == "Momentum" then
			return `{who} {if who == "You" then "have" else "has"} {e.amount} Momentum` -- P6
		elseif (e.status == "Evade" or e.status == "Deflect") and e.turns == 0 then
			return `The wind around {if who == "You" then "you" else who} is still gathering: no ward this round` -- P6
		elseif e.status == "Evade" then
			return `{who} {if who == "You" then "are" else "is"} veiled in wind: the next spell aimed only at {if who
					== "You"
				then "you"
				else "them"} misses` -- P6
		elseif e.status == "Deflect" then
			return `A turning wind guards {if who == "You" then "you" else who}: the next spell aimed only at {if who
					== "You"
				then "you"
				else "them"} is thrown aside` -- P6
		elseif e.status == "Reflect" then
			return `{who} {if who == "You" then "are" else "is"} warded by mirror ice (reflects up to {e.amount})`
		end
		return `{who} is burning`
	elseif e.kind == "StatusTick" and e.status == "Freeze" then
		return `{nameOf(state, e.targetId)} is frozen and loses the turn`
	elseif e.kind == "StatusTick" and e.status == "Interrupt" then
		if (e :: any).spellId then -- P13: the server names the spell that fizzled
			return `{possessive(nameOf(state, e.targetId))} {spellName((e :: any).spellId)} fizzles!`
		end
		return `{possessive(nameOf(state, e.targetId))} spell fizzles` -- G43
	elseif e.kind == "StatusTick" and e.status == "Reflect" then
		return `{possessive(nameOf(state, e.targetId))} mirror ice sends {e.amount} back`
	elseif e.kind == "StatusTick" and e.status == "Focused" then
		return `{possessive(nameOf(state, e.targetId))} focus holds: the interrupt is shrugged off` -- P14
	elseif e.kind == "StatusTick" and e.status == "Bond" then
		return `Life Bond shares {e.amount} of {possessive(nameOf(state, e.targetId))} damage` -- P5
	elseif e.kind == "StatusTick" and e.status == "Storm" then
		return `{possessive(nameOf(state, e.targetId))} storm is full: it gathers Stormbreak` -- P9
	elseif e.kind == "StatusTick" and e.status == "Momentum" then
		local who = nameOf(state, e.targetId)
		return `{who} {if who == "You" then "spend" else "spends"} {e.amount} Momentum` -- P6
	elseif e.kind == "StatusTick" and e.status == "Evade" then
		return `The attack on {nameOf(state, e.targetId)} misses: blown aside by Wind Veil` -- P6
	elseif e.kind == "StatusTick" and e.status == "Deflect" then
		return `Deflection! The attack on {nameOf(state, e.targetId)} is thrown onto another enemy` -- P6
	elseif e.kind == "StatusTick" and e.status == "Vitality" then
		local who = nameOf(state, e.targetId)
		return `{who} {if who == "You" then "spend" else "spends"} {e.amount} Vitality` -- P5
	elseif e.kind == "StatusTick" and e.status == "Mark" then
		return `{possessive(nameOf(state, e.targetId))} mark went off (+{e.amount}%)`
	elseif e.kind == "Reaction" then
		return reactionLine(state, e)
	elseif e.kind == "Revived" then
		return `{nameOf(state, e.targetId)} {if e.targetId == state.myId then "rise" else "rises"} from the ashes with {e.health} health` -- G44
	elseif e.kind == "EnergyGained" then
		-- G39
		local who = nameOf(state, e.targetId)
		if e.amount == 0 then
			return `{possessive(who)} energy is already full`
		end
		return `{who} gained {e.amount} energy`
	elseif e.kind == "BossPhase" then
		return `{nameOf(state, e.participantId)}: {e.name}!` -- P9
	elseif e.kind == "Joined" then
		return `{nameOf(state, e.participantId)} joins the battle!` -- P12
	elseif e.kind == "Reinforced" then
		return `{nameOf(state, e.participantId)} joins the fight` -- P12
	elseif e.kind == "Summoned" then
		return `{nameOf(state, e.sourceId)} calls {nameOf(state, e.participantId)} to its side` -- P9
	elseif e.kind == "ChargeStarted" then
		-- P9
		return `{nameOf(state, e.casterId)} winds up {spellName(e.spellId)} at {targetName(state, e.targetId)}`
	elseif e.kind == "TurnOrder" then
		return `Turn order: {orderText(state, e.slots)}` -- G42
	elseif e.kind == "ChargeBroken" then
		local how = if e.reason == "Freeze" then "frozen" else "interrupted"
		return `{possessive(nameOf(state, e.casterId))} {spellName(e.spellId)} is broken ({how})` -- P9
	elseif e.kind == "Cleansed" then
		-- P9
		local who = nameOf(state, e.targetId)
		if e.burns == 0 and e.weakness == 0 and not e.freeze and not e.delay then
			return `{who} had nothing to cleanse`
		end
		return `{who} {if who == "You" then "are" else "is"} cleansed`
	elseif e.kind == "Dispelled" then
		-- G35
		local who = possessive(nameOf(state, e.targetId))
		if e.shield > 0 and e.charm > 0 then
			return `{who} shield ({e.shield}) and boost were broken`
		elseif e.shield > 0 then
			return `{who} shield ({e.shield}) was broken`
		elseif e.charm > 0 then
			return `{who} boost was broken`
		end
		return nil
	elseif e.kind == "Passed" then
		return `{nameOf(state, e.participantId)} passed`
	elseif e.kind == "Defeated" then
		return `{nameOf(state, e.participantId)} fell`
	elseif e.kind == "BattleEnded" then
		if e.outcome == "Victory" then
			return "Victory!"
		elseif e.reason == "OutOfSpells" then
			return "Defeat: out of spells" -- P15
		elseif e.reason == "TimeLimit" then
			return "Defeat: the battle ran too long" -- P15
		end
		return "Defeat"
	end
	return nil
end

local function pushLog(state: State, line: string?)
	if line then
		table.insert(state.log, line)
		while #state.log > BattleState.LogLines do
			table.remove(state.log, 1)
		end
		table.insert(state.history, line) -- P8c
		while #state.history > BattleState.HistoryLines do
			table.remove(state.history, 1)
		end
	end
end

-- P8c: counts what players did, as each event lands. Only players get a tally.
local function tally(state: State, event: PresentationEvent)
	local function of(id: string?): Tally?
		local p = participant(state, id)
		if not p or p.kind ~= "Player" or not id then
			return nil
		end
		local t = state.tallies[id]
		if not t then
			t = { damage = 0, healing = 0, shielding = 0, spells = 0, teamUps = 0, biggestHit = 0 }
			state.tallies[id] = t
		end
		return t
	end
	local e = event :: any
	if e.kind == "SpellCast" then
		state.lastCasterId = e.casterId
		local t = of(e.casterId)
		if t then
			t.spells += 1
		end
	elseif e.kind == "Damage" and e.sourceId then
		local target = participant(state, e.targetId)
		local t = of(e.sourceId)
		if t and target and target.team ~= "Players" then
			local hit = e.amount + e.absorbed
			t.damage += hit
			t.biggestHit = math.max(t.biggestHit, hit)
		end
	elseif e.kind == "Healed" and e.sourceId then
		local t = of(e.sourceId)
		if t then
			t.healing += e.amount
		end
	elseif e.kind == "ShieldGained" then
		local t = of(state.lastCasterId)
		if t then
			t.shielding += e.amount
		end
	elseif e.kind == "Reaction" and e.category ~= "Solo" then -- P10p: a player's own elemental isn't a team-up
		local t = of(e.sourceId)
		if t then
			t.teamUps += 1
		end
	elseif e.kind == "PhaseChanged" then
		state.lastCasterId = nil -- end-of-round shields (none yet) and ticks name nobody
	end
end

-- P8c: open or close the full battle log.
function BattleState.toggleLog(state: State)
	state.logOpen = not state.logOpen
end

local function number(n: number): string
	local text = tostring(math.floor(n))
	local out = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1,")))
	return (string.gsub(out, "^,", ""))
end

-- P8c: the banner's numbers: the result and its rounds, then each player's line (you first).
function BattleState.summary(state: State): { string }
	local snapshot = state.snapshot
	if not snapshot then
		return {}
	end
	local rounds = if snapshot.round == 1 then "1 round" else `{snapshot.round} rounds`
	local lines = { if snapshot.outcome == "Victory" then `Won in {rounds}` else `Lost after {rounds}` }
	local players = {}
	for _, p in snapshot.participants do
		if p.kind == "Player" then
			table.insert(players, p)
		end
	end
	table.sort(players, function(a, b)
		if (a.id == state.myId) ~= (b.id == state.myId) then
			return a.id == state.myId
		end
		return a.id < b.id
	end)
	for _, p in players do
		local t = state.tallies[p.id]
			or { damage = 0, healing = 0, shielding = 0, spells = 0, teamUps = 0, biggestHit = 0 }
		local parts = { `{number(t.damage)} damage` }
		if t.healing > 0 then
			table.insert(parts, `{number(t.healing)} healed`)
		end
		if t.shielding > 0 then
			table.insert(parts, `{number(t.shielding)} shielded`)
		end
		if t.teamUps > 0 then
			table.insert(parts, if t.teamUps == 1 then "1 team-up" else `{t.teamUps} team-ups`)
		end
		table.insert(parts, if t.spells == 1 then "1 spell" else `{t.spells} spells`)
		local who = if p.id == state.myId then "You" else p.displayName
		table.insert(lines, `{who}: {table.concat(parts, " · ")}`)
	end
	return lines
end

-- Queues a round's events to be shown (U23) and returns how many seconds from `now` its effects start playing:
-- after any batch still playing. Without `now`, the log lines are added at once and nothing waits.
function BattleState.applyPresentation(state: State, batch: PresentationBatch, now: number?): number
	for _, event in batch.events do
		if event.kind == "BattleEnded" then
			state.endReason = event.reason -- P15
		end
	end
	if not now then
		for _, event in batch.events do
			pushLog(state, BattleState.describe(state, event))
			tally(state, event) -- P8c
		end
		return 0
	end
	dropPlayback(state, batch.battleId)
	local _, finish, landsAt = EffectPlan.plan(batch.events, { reduceMotion = state.reduceMotion })
	local startAt = math.max(now, state.playbackEnd)
	local at = {}
	for i, event in batch.events do
		at[i] = startAt + (landsAt[i] or 0)
		-- Described when it lands, so names from a snapshot that arrives meanwhile are known.
		table.insert(state.pendingLog, { at = at[i], event = event })
	end
	table.insert(state.playing, { battleId = batch.battleId, events = batch.events, landsAt = at })
	state.playbackEnd = startAt + finish
	return startAt - now
end

-- A batch 7: a callout for an event that has just landed (team-ups and boss phases), queued after any showing.
local function callout(state: State, event: PresentationEvent, now: number)
	local made: TelegraphArt.Callout? = nil
	if event.kind == "Reaction" then
		made = TelegraphArt.reaction(event.reaction, (event :: any).category) -- P10p
	elseif event.kind == "BossPhase" then
		local boss = participant(state, event.participantId)
		made = TelegraphArt.bossPhase(event.name, TelegraphArt.phaseSchool(boss and boss.enemyKind, event.phase))
	end
	if not made then
		return
	end
	local queue = state.callouts
	while queue[1] and queue[1].from + BattleState.CalloutSeconds <= now do
		table.remove(queue, 1)
	end
	if #queue >= BattleState.MaxCallouts then
		return
	end
	local last = queue[#queue]
	local from = if last then math.max(now, last.from + BattleState.CalloutSeconds) else now
	table.insert(queue, { callout = made, from = from })
end

-- Call every frame (U23): adds log lines whose moment has come and, once everything queued has been shown, applies
-- the snapshot and hand that were waiting. Returns true when the snapshot changed.
function BattleState.advance(state: State, now: number): boolean
	while state.pendingLog[1] and state.pendingLog[1].at <= now do
		local item = table.remove(state.pendingLog, 1) :: any
		pushLog(state, BattleState.describe(state, item.event))
		tally(state, item.event) -- P8c
		callout(state, item.event, now) -- A batch 7
	end
	if now < state.playbackEnd then
		return false
	end
	state.playing = {}
	local snapshot, hand = state.pendingSnapshot, state.pendingHand
	state.pendingSnapshot, state.pendingHand = nil, nil
	if snapshot then
		BattleState.applySnapshot(state, snapshot)
	end
	if hand then
		BattleState.applyHand(state, hand)
	end
	return snapshot ~= nil
end

-- What a participant looks like on screen at `now` (U23): the state before the round being shown, plus every event
-- that has landed so far. The server's numbers replace it once the round has been shown.
local function setStatus(p: ParticipantPublic, kind: CombatTypes.StatusKind, amount: number, turns: number?)
	for i, status in p.statuses do
		if status.kind == kind then
			p.statuses[i] = { kind = kind, amount = amount, turnsLeft = turns }
			return
		end
	end
	table.insert(p.statuses, { kind = kind, amount = amount, turnsLeft = turns })
end

local function statusAmount(p: ParticipantPublic, kind: string): number
	for _, status in p.statuses do
		if status.kind == kind then
			return status.amount
		end
	end
	return 0
end

local function landEvent(p: ParticipantPublic, event: PresentationEvent)
	-- P10a: a charge shows from the moment it starts until it is released or broken, not until the round has played.
	local charging = p.charging
	if event.kind == "ChargeStarted" and event.casterId == p.id then
		p.charging = { spellId = event.spellId, targetId = event.targetId, landsRound = event.landsRound }
	elseif
		(event.kind == "ChargeBroken" and event.casterId == p.id)
		or (event.kind == "SpellCast" and event.casterId == p.id and charging and charging.spellId == event.spellId)
	then
		p.charging = nil
	end
	if event.kind == "SpellCast" and event.casterId == p.id then
		-- G29: a damaging spell uses up its caster's charm and weakness as it goes (A batch 6: the auras go with it).
		local spell = SpellConfig.ById[event.spellId]
		if spell and StatusArt.dealsDamage(spell) then
			for _, kind in { "Charm", "Weakness" } :: { CombatTypes.StatusKind } do
				if statusAmount(p, kind) > 0 then
					setStatus(p, kind, 0)
				end
			end
		end
	elseif event.kind == "Damage" and event.targetId == p.id then
		p.health = math.max(0, p.health - event.amount)
		if event.absorbed > 0 then
			setStatus(p, "Shield", math.max(0, statusAmount(p, "Shield") - event.absorbed))
		end
	elseif event.kind == "Healed" and event.targetId == p.id then
		p.health = math.min(p.maxHealth, p.health + event.amount)
	elseif event.kind == "ShieldGained" and event.targetId == p.id then
		setStatus(p, "Shield", statusAmount(p, "Shield") + event.amount)
	elseif event.kind == "StatusApplied" and event.targetId == p.id then
		if event.status == "Burn" then
			setStatus(p, "Burn", event.amount, event.turns)
		elseif event.status == "Regen" then
			setStatus(p, "Regen", event.amount, event.turns) -- G41
		elseif event.status == "Bond" then
			setStatus(p, "Bond", event.amount, event.turns) -- P5
		elseif event.status == "Focused" then
			setStatus(p, "Focused", 0, event.turns) -- P14
		elseif event.status == "Vitality" then
			setStatus(p, "Vitality", event.amount) -- P5: the charges it has now
		elseif event.status == "Momentum" then
			setStatus(p, "Momentum", event.amount) -- P6
		elseif (event.status == "Evade" or event.status == "Deflect") and (event.turns or 0) > 0 then
			setStatus(p, event.status, 0, event.turns) -- P6
		elseif event.status == "Hasted" or event.status == "Delayed" then
			setStatus(p, event.status, event.amount, event.turns) -- G42
		elseif event.status == "Vulnerable" then
			setStatus(p, "Vulnerable", event.amount, event.turns) -- P9
		elseif event.status == "Taunt" then
			setStatus(p, "Taunt", 0, event.turns) -- G37
		elseif event.status == "Freeze" or event.status == "Interrupt" then
			if (event.turns or 0) > 0 then
				setStatus(p, event.status, 0, event.turns) -- G43 (A batch 6): a stun shows until its spell fizzles
			end
		elseif
			event.status == "Charm"
			or event.status == "Weakness"
			or event.status == "Mark"
			or event.status == "Reflect"
		then
			setStatus(p, event.status, math.max(statusAmount(p, event.status), event.amount))
		end
	elseif event.kind == "StatusTick" and event.status == "Regen" and event.targetId == p.id then
		-- G41: one round of healing used (the Healed event that follows adds the health)
		for i, status in p.statuses do
			if status.kind == "Regen" then
				local left = (status.turnsLeft or 1) - 1
				if left <= 0 then
					table.remove(p.statuses, i)
				else
					p.statuses[i] = { kind = "Regen", amount = status.amount, turnsLeft = left }
				end
				break
			end
		end
	elseif event.kind == "StatusTick" and event.status == "Reflect" and event.targetId == p.id then
		setStatus(p, "Reflect", math.max(0, statusAmount(p, "Reflect") - event.amount)) -- G38
	elseif event.kind == "StatusTick" and event.status == "Vitality" and event.targetId == p.id then
		setStatus(p, "Vitality", 0) -- P5: all spent
	elseif event.kind == "StatusTick" and event.status == "Momentum" and event.targetId == p.id then
		setStatus(p, "Momentum", 0) -- P6: all spent
	elseif
		event.kind == "StatusTick"
		and (event.status == "Evade" or event.status == "Deflect" or event.status == "Focused")
		and event.targetId == p.id
	then
		for i = #p.statuses, 1, -1 do -- P6: used up
			if p.statuses[i].kind == event.status then
				table.remove(p.statuses, i)
			end
		end
	elseif event.kind == "StatusTick" and event.status == "Interrupt" and event.targetId == p.id then
		for i = #p.statuses, 1, -1 do -- G43: the stunned spell fizzled
			if p.statuses[i].kind == "Interrupt" then
				table.remove(p.statuses, i)
			end
		end
	elseif event.kind == "StatusTick" and event.status == "Mark" and event.targetId == p.id then
		setStatus(p, "Mark", 0) -- G36: used up
	elseif event.kind == "Reaction" and event.reaction == "ThermalShatter" and event.targetId == p.id then
		-- G40: every burn on it is gone
		for i = #p.statuses, 1, -1 do
			if p.statuses[i].kind == "Burn" then
				table.remove(p.statuses, i)
			end
		end
	elseif event.kind == "Reaction" and event.reaction == "Overcharge" and event.targetId == p.id then
		-- P7: each burn on it loses a turn
		for i = #p.statuses, 1, -1 do
			local status = p.statuses[i]
			if status.kind == "Burn" then
				local left = (status.turnsLeft or 1) - 1
				if left <= 0 then
					table.remove(p.statuses, i)
				else
					p.statuses[i] = { kind = "Burn", amount = status.amount, turnsLeft = left }
				end
			end
		end
	elseif event.kind == "Revived" and event.targetId == p.id then
		p.health = event.health -- G44: back with a clean slate
		p.revived = true
		table.clear(p.statuses)
	elseif event.kind == "EnergyGained" and event.targetId == p.id then
		p.energy += event.amount -- G39
	elseif event.kind == "Cleansed" and event.targetId == p.id then
		-- P9: burns, weakness and a coming freeze are gone
		for i = #p.statuses, 1, -1 do
			local kind = p.statuses[i].kind
			if kind == "Burn" or kind == "Weakness" or kind == "Delayed" or (kind == "Freeze" and event.freeze) then
				table.remove(p.statuses, i)
			end
		end
	elseif event.kind == "Dispelled" and event.targetId == p.id then
		setStatus(p, "Shield", 0) -- G35
		setStatus(p, "Charm", 0)
	elseif event.kind == "Defeated" and event.participantId == p.id then
		p.health = 0
	end
end

local function shownParticipant(state: State, p: ParticipantPublic, now: number): ParticipantPublic
	if #state.playing == 0 then
		return p
	end
	local copy = table.clone(p)
	copy.statuses = table.clone(p.statuses)
	for _, batch in state.playing do
		for i, event in batch.events do
			if batch.landsAt[i] <= now then
				landEvent(copy, event)
			end
		end
	end
	return copy
end

-- P10a: a round is playing on screen (its events still landing, or its snapshot still waiting to apply).
function BattleState.isPlaying(state: State): boolean
	return #state.playing > 0
end

-- The snapshot as the screen shows it at `now` (U23), for the arena's status looks.
function BattleState.shownSnapshot(state: State, now: number): BattleSnapshot?
	local snapshot = state.snapshot
	if not snapshot or #state.playing == 0 then
		return snapshot
	end
	local copy = table.clone(snapshot)
	copy.participants = {}
	for _, p in snapshot.participants do
		table.insert(copy.participants, shownParticipant(state, p, now))
	end
	return copy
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
		and #state.playing == 0 -- U23: not while a round is still being shown
end

local function selectedSpell(state: State): SpellConfig.Spell?
	local hand = state.hand
	if not hand or not state.selectedCardId then
		return nil
	end
	if state.selectedCardId == BattleRules.Wand.CardId then
		return if hand.wand then SpellConfig.get(hand.wand) else nil -- P17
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
		if spell.targeting == "FallenAlly" then
			-- G44: only fallen teammates who are still here and haven't been brought back before
			if p.health <= 0 and p.team == mine.team and p.id ~= mine.id and p.connected and not p.revived then
				result[p.id] = true
			end
		elseif p.health > 0 then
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
	-- P8a: a tap means the selection decides what's shown (touch screens can leave a stale hover behind).
	state.hoverCardId = nil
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

-- P8a: the mouse is over a card (nil: over none). Only changes which card is shown enlarged (P8a2).
function BattleState.hoverCard(state: State, cardId: string?)
	state.hoverCardId = cardId
end

-- P8f: a card held down by touch (nil: let go). Details only: it does not pick the card.
function BattleState.holdCard(state: State, cardId: string?)
	state.holdCardId = cardId
end

-- P8b: the mouse is over a panel row (nil: over none), or a row is held down by touch. Details only.
function BattleState.hoverRow(state: State, participantId: string?)
	state.hoverRowId = participantId
end

function BattleState.holdRow(state: State, participantId: string?)
	state.holdRowId = participantId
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

-- P15: throw the selected card away (finite decks). It isn't the round's action.
function BattleState.discard(state: State): ClientRequest?
	local snapshot, cardId = state.snapshot, state.selectedCardId
	if not snapshot or not (state.hand and state.hand.pile) or not cardId or not BattleState.canAct(state) then
		return nil
	end
	state.selectedCardId = nil
	return { kind = "Discard", battleId = snapshot.battleId, round = snapshot.round, cardId = cardId }
end

-- P17: pick the wand (or put it down): then a target, like a single-target card.
function BattleState.tapWand(state: State)
	local snapshot = state.snapshot
	if not snapshot or not (state.hand and state.hand.wand) or not BattleState.canAct(state) then
		return
	end
	local id = BattleRules.Wand.CardId
	state.hoverCardId = nil
	state.selectedCardId = if state.selectedCardId == id then nil else id
end

-- P15: open or close the deck list.
function BattleState.toggleDeck(state: State)
	state.deckOpen = not state.deckOpen
end

-- P15: the deck counter and list (finite decks), from the private hand.
local function deckInfo(state: State): (
	{ text: string, short: string, warning: "None" | "Low" | "Empty" | "Out" }?,
	SpellDetails.Details?
)
	local hand, snapshot = state.hand, state.snapshot
	local pile = hand and hand.pile
	if not snapshot or not snapshot.finiteDeck or not pile then
		return nil, nil
	end
	local left, inHand, used = 0, 0, 0
	local lines = {}
	for _, entry in pile do
		left += entry.deck
		inHand += entry.hand
		used += entry.used
		local spell = SpellConfig.get(entry.spellId)
		local total = entry.deck + entry.hand + entry.used
		table.insert(
			lines,
			`{if spell then spell.displayName else entry.spellId}: {entry.deck} of {total} left to draw`
				.. (if entry.hand > 0 then `, {entry.hand} in hand` else "")
		)
	end
	table.sort(lines)
	local total = left + inHand + used
	local warning: "None" | "Low" | "Empty" | "Out" = if left + inHand == 0
		then "Out"
		elseif left == 0 then "Empty"
		elseif left <= 3 then "Low"
		else "None"
	local details: SpellDetails.Details = {
		title = "Your deck",
		school = "",
		titleColor = "Gold",
		header = `{total} cards · {left} to draw · {inHand} in hand · {used} used. No reshuffle.`,
		lines = lines,
		teamUps = {},
	}
	return { text = `Deck {left}/{total} · Used {used}`, short = tostring(left), warning = warning }, details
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
	local shield, burnTurns, burnDamage, burnStacks = 0, 0, 0, 0
	local frozen, frozenTurns, charm, weakness, mark = false, 0, 0, 0, 0
	local taunting, tauntTurns = false, 0
	local stunned = false
	local reflect = 0
	local regenTurns = 0
	local bondTurns, vitality = 0, 0
	local focusedTurns = 0 -- P14
	local momentum, ward, wardTurns = 0, nil :: string?, 0 -- P6
	local guard, storm, vulnerable, vulnerableTurns = 0, nil :: string?, 0, 0
	local haste, hasteTurns, delay, delayTurns = 0, 0, 0, 0 -- G42
	local burnFromEnemy = false
	for _, status in p.statuses do
		if status.kind == "Shield" then
			shield += status.amount
		elseif status.kind == "Burn" then
			local by = if status.sourceId then participant(state, status.sourceId) else nil
			burnFromEnemy = burnFromEnemy or (p.kind == "Player" and by ~= nil and by.kind == "Enemy") -- P10p
			burnTurns = math.max(burnTurns, status.turnsLeft or 1)
			burnDamage += status.amount -- P8b
			burnStacks += 1
		elseif status.kind == "Freeze" then
			frozen = true
			frozenTurns = math.max(frozenTurns, status.turnsLeft or 1)
		elseif status.kind == "Charm" then
			charm = math.max(charm, status.amount)
		elseif status.kind == "Weakness" then
			weakness = math.max(weakness, status.amount)
		elseif status.kind == "Mark" then
			mark = math.max(mark, status.amount)
		elseif status.kind == "Interrupt" then
			stunned = true
		elseif status.kind == "Taunt" then
			taunting = true
			tauntTurns = math.max(tauntTurns, status.turnsLeft or 1)
		elseif status.kind == "Reflect" then
			reflect = math.max(reflect, status.amount)
		elseif status.kind == "Regen" then
			regenTurns = math.max(regenTurns, status.turnsLeft or 1)
		elseif status.kind == "Bond" then
			bondTurns = math.max(bondTurns, status.turnsLeft or 1) -- P5
		elseif status.kind == "Focused" then
			focusedTurns = math.max(focusedTurns, status.turnsLeft or 1) -- P14
		elseif status.kind == "Vitality" then
			vitality = status.amount -- P5
		elseif status.kind == "Momentum" then
			momentum = status.amount -- P6
		elseif status.kind == "Evade" then
			ward = `Veiled ({status.turnsLeft or 1})` -- P6
			wardTurns = status.turnsLeft or 1
		elseif status.kind == "Deflect" then
			ward = `Deflecting ({status.turnsLeft or 1})` -- P6
			wardTurns = status.turnsLeft or 1
		elseif status.kind == "Guarded" then
			guard = status.amount -- P9
		elseif status.kind == "Storm" then
			storm = `{status.amount}/{status.turnsLeft or status.amount}` -- P9: turnsLeft carries the max
		elseif status.kind == "Vulnerable" then
			vulnerable = status.amount -- P9
			vulnerableTurns = status.turnsLeft or 0
		elseif status.kind == "Hasted" then
			haste, hasteTurns = status.amount, status.turnsLeft or 1 -- G42
		elseif status.kind == "Delayed" then
			delay, delayTurns = status.amount, status.turnsLeft or 1 -- G42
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
	-- P9: telegraphs. A charged attack landing this round comes first; then the rest of the plan; else a charge
	-- still winding up.
	local intentParts = {}
	local danger = false
	local intentKind: string? = nil
	for _, telegraph in p.intents or {} do
		local planned = SpellConfig.ById[telegraph.spellId]
		if telegraph.charged then
			intentKind = "Charge"
		elseif planned and not intentKind then
			intentKind = TelegraphArt.intentOf(planned)
		end
		local who = targetName(state, telegraph.targetId)
		local spell = SpellConfig.ById[telegraph.spellId]
		-- G42: in a battle ordered by initiative: before or after your ordinary spells.
		local speed = telegraph.speed
		-- Fast: ahead of players' ordinary spells (they get PlayerBonus); slow: behind even players' slow spells.
		local bonus = BattleRules.Initiative.PlayerBonus
		local when = if speed and speed > bonus then " (fast)" elseif speed and speed < 0 then " (slow)" else ""
		if telegraph.charged then
			danger = true
			table.insert(intentParts, 1, `{spellName(telegraph.spellId)} lands on {who} this round!{when}`)
		elseif spell and spell.charge then
			table.insert(intentParts, `winds up {spellName(telegraph.spellId)} at {who}{when}`)
		elseif spell and SpellDetails.interrupts(spell) then
			-- P14: an enemy interrupt: it goes before ordinary spells and the target's spell fizzles.
			danger = true
			table.insert(intentParts, 1, `{spellName(telegraph.spellId)} at {who}: fizzles their spell! (fast)`)
		else
			table.insert(intentParts, `{spellName(telegraph.spellId)} at {who}{when}`)
		end
	end
	local intent: string? = if #intentParts > 0 then "Next: " .. table.concat(intentParts, ", ") else nil
	if not intent and p.charging and p.health > 0 then
		intent = `Charging {spellName(p.charging.spellId)} at {targetName(state, p.charging.targetId)}`
		intentKind = "Charge"
	end
	local row: RowView = {
		id = p.id,
		name = if p.id == state.myId then `{p.displayName} (you)` else p.displayName,
		isMe = p.id == state.myId,
		health = p.health,
		maxHealth = p.maxHealth,
		healthFraction = if p.maxHealth > 0 then math.clamp(p.health / p.maxHealth, 0, 1) else 0,
		healthText = `{p.health} / {p.maxHealth}`,
		shield = shield,
		burnTurns = burnTurns,
		burnDamage = burnDamage,
		burnStacks = burnStacks,
		isEnemy = p.team ~= "Players",
		frozen = frozen,
		frozenTurns = frozenTurns,
		stunned = stunned,
		charm = charm,
		weakness = weakness,
		mark = mark,
		taunting = taunting,
		tauntTurns = tauntTurns,
		reflect = reflect,
		regenTurns = regenTurns,
		bondTurns = bondTurns,
		focusedTurns = focusedTurns,
		vitality = vitality,
		momentum = momentum,
		ward = ward,
		wardTurns = wardTurns,
		weakTo = if #weakTo > 0 then table.concat(weakTo, ", ") else nil,
		guard = guard,
		storm = storm,
		vulnerable = vulnerable,
		vulnerableTurns = vulnerableTurns,
		haste = haste,
		hasteTurns = hasteTurns,
		delay = delay,
		delayTurns = delayTurns,
		intent = intent,
		intentDanger = danger,
		intentKind = intentKind,
		energy = p.energy,
		ready = p.hasActed,
		connected = p.connected,
		defeated = p.health <= 0,
		targetable = targets[p.id] == true,
		reactionLines = {},
		planLines = {},
		burnFromEnemy = burnFromEnemy,
		chips = {},
	}
	return row
end

-- P10p: the reaction hints for this planning moment: each card's, the chosen card's per target, enemies' reactions
-- coming at players, and teammates' chosen spells. Worked out again only when the snapshot, hand or choice changes.
type Reactions = {
	key: string,
	cards: { [string]: ReactionHints.CardHint },
	targets: { [string]: { ReactionHints.Hint } },
	threats: { [string]: { ReactionHints.Hint } },
}
local function reactionsFor(state: State): Reactions?
	local snapshot, hand, myId = state.snapshot, state.hand, state.myId
	if not snapshot or not myId or snapshot.phase ~= "Planning" then
		return nil
	end
	local key = `{snapshot.battleId}|{snapshot.seq}|{if hand then hand.seq else 0}|{state.selectedCardId or ""}`
	local cached = state.reactions
	if cached and cached.key == key then
		return cached
	end
	local made: Reactions =
		{ key = key, cards = {}, targets = {}, threats = ReactionHints.enemyThreats(snapshot, myId) }
	if hand and hand.battleId == snapshot.battleId then
		for _, card in hand.cards do
			local spell = SpellConfig.get(card.spellId)
			if spell then
				local hints = ReactionHints.forSpell(snapshot, myId, spell, nil)
				made.cards[card.cardId] = ReactionHints.card(hints) :: any
				if card.cardId == state.selectedCardId then
					for _, h in hints do
						-- Stormguard rides on the whole spell: it shows on every target.
						local ids = if h.targetId then { h.targetId } else {}
						if not h.targetId then
							for id in BattleState.validTargets(state) do
								table.insert(ids, id)
							end
						end
						for _, id in ids do
							local list = made.targets[id] or {}
							made.targets[id] = list
							table.insert(list, h)
						end
					end
				end
			end
		end
	end
	state.reactions = made
	return made
end

-- P10p: adds the reaction hints and a teammate's chosen spell to a row, then its chips.
local function finishRow(state: State, row: RowView, p: ParticipantPublic, reactions: Reactions?, handSpells: { any })
	local snapshot = state.snapshot :: BattleSnapshot
	if reactions then
		local list = reactions.targets[row.id]
		local threats = reactions.threats[row.id]
		if list and #list > 0 then
			local ready = false
			for _, h in list do
				ready = ready or h.status == "Ready"
				table.insert(row.reactionLines, h.line)
			end
			row.reaction = list[1].chip .. (if #list > 1 then ` +{#list - 1}` else "")
			row.reactionStatus = if ready then "Ready" else "Potential"
		end
		if threats and #threats > 0 then
			for _, h in threats do
				table.insert(row.reactionLines, h.line)
			end
			if not row.reaction then
				row.reaction, row.reactionStatus = threats[1].chip, "Enemy"
			end
		end
		if p.kind == "Player" and p.id ~= state.myId and state.myId then
			row.plan = ReactionHints.planText(snapshot, state.myId, p)
			row.planLines = ReactionHints.planHelps(snapshot, state.myId, p, handSpells)
		end
	end
	row.chips = StatusChips.forRow(row)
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

-- P8a2: card faces, made once per spell (the view is rebuilt every frame; spells never change in a session).
local faces: { [string]: SpellDetails.Face } = {}
local function faceOf(spell: SpellConfig.Spell, initiative: boolean): SpellDetails.Face
	local key = `{spell.id}:{initiative}`
	local face = faces[key]
	if not face then
		face = SpellDetails.face(spell, { initiative = initiative })
		faces[key] = face
	end
	return face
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
		initiative = snapshot ~= nil and snapshot.initiative == true,
		handLowered = snapshot ~= nil
			and snapshot.phase ~= "Finished"
			and (snapshot.phase ~= "Planning" or BattleState.isPlaying(state)),
		passEnabled = BattleState.canAct(state),
		discardEnabled = false,
		wand = nil,
		deck = nil,
		hint = "",
		log = table.clone(state.log),
		logOpen = state.logOpen,
		history = if state.logOpen then table.clone(state.history) else {},
		inspect = nil,
		inspectHeld = false,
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

	local reactions = if BattleState.canAct(state) or (snapshot.phase == "Planning" and #state.playing == 0)
		then reactionsFor(state)
		else nil -- P10p: only while planning (not while a round is still being shown)
	local handSpells = {}
	if state.hand then
		for _, card in state.hand.cards do
			local spell = SpellConfig.get(card.spellId)
			if spell then
				table.insert(handSpells, spell)
			end
		end
	end
	for _, p in snapshot.participants do
		local row = rowView(state, shownParticipant(state, p, now), targets)
		finishRow(state, row, p, reactions, handSpells)
		table.insert(if p.team == "Players" then view.party else view.enemies, row)
	end

	local hand = state.hand
	if hand and hand.battleId == snapshot.battleId then
		-- P8a2: the enlarged card: the hovered one if it is still in the hand, else the selected one. P10l (iOS
		-- playtest): only while the player can still act: once their spell is in, the hand sinks out of the way and a
		-- grown card stood over the middle of the fight until the round played.
		local zoomId = nil
		if snapshot.phase ~= "Finished" and BattleState.canAct(state) then
			for _, id in { state.hoverCardId, state.selectedCardId } do
				for _, card in hand.cards do
					if zoomId == nil and card.cardId == id then
						zoomId = id
					end
				end
			end
		end
		local inspectId = if snapshot.phase ~= "Finished" then state.holdCardId or state.hoverCardId else nil
		for _, card in hand.cards do
			local spell = SpellConfig.get(card.spellId)
			table.insert(view.cards, {
				cardId = card.cardId,
				spellId = card.spellId,
				inspected = card.cardId == inspectId,
				name = if spell then spell.displayName else card.spellId,
				-- G42: in an initiative battle, cards say when they go off.
				description = if spell
					then (if snapshot.initiative and SpellSpeed.label(spell)
						then `{SpellSpeed.label(spell)}. {spell.description}`
						else spell.description)
					else "",
				school = if spell then spell.school else "",
				cost = card.energyCost,
				playable = card.playable,
				selected = card.cardId == state.selectedCardId,
				shaking = card.cardId == state.shakeCardId and now < state.shakeUntil,
				zoomed = card.cardId == zoomId,
				face = if spell then faceOf(spell, snapshot.initiative == true) else nil,
				reaction = if reactions and BattleState.canAct(state) then reactions.cards[card.cardId] else nil, -- P10p
			})
		end
	end

	-- P8b: a fighter's details: the held row, else the hovered one.
	local function rowDetails(id: string?): SpellDetails.Details?
		for _, list in { view.party, view.enemies } do
			for _, row in list do
				if id and row.id == id then
					return StatusChips.details(row)
				end
			end
		end
		return nil
	end
	local held = rowDetails(state.holdRowId)
	view.inspect, view.inspectHeld = held or rowDetails(state.hoverRowId), held ~= nil
	-- P15: the deck counter; its list shows in the details panel while open (a held or hovered row wins).
	local deck, deckDetails = deckInfo(state)
	view.deck = if snapshot.phase ~= "Finished" then deck else nil
	if deckDetails and state.deckOpen and not view.inspect and snapshot.phase ~= "Finished" then
		view.inspect, view.inspectHeld = deckDetails, true
	end
	view.discardEnabled = state.hand ~= nil
		and state.hand.pile ~= nil -- P17: this player's deck is finite
		and state.selectedCardId ~= nil
		and state.selectedCardId ~= BattleRules.Wand.CardId
		and BattleState.canAct(state)
	local hasWand = state.hand ~= nil and state.hand.wand ~= nil
	if hasWand then -- P17
		view.wand = {
			enabled = BattleState.canAct(state),
			selected = state.selectedCardId == BattleRules.Wand.CardId,
		}
	end

	-- A batch 7: the callout showing now.
	for _, item in state.callouts do
		local progress = (now - item.from) / BattleState.CalloutSeconds
		if progress >= 0 and progress < 1 then
			local c = item.callout
			view.callout = { text = c.text, colors = c.colors, style = c.style, progress = progress }
			break
		end
	end

	if snapshot.phase == "Finished" and snapshot.outcome then
		view.banner = {
			outcome = snapshot.outcome,
			rematchText = if state.rematchRequested then "Waiting for the others..." else "Rematch",
			rematchEnabled = not state.rematchRequested and not state.leaving,
			leaveEnabled = not state.leaving,
			summary = BattleState.summary(state),
		}
	end

	-- Hint line, most important first.
	local mine = me(state)
	local spell = selectedSpell(state)
	if state.notice and now < state.noticeUntil then
		view.hint = state.notice
	elseif not state.myId and BattleState.joining(state) then
		view.hint = "Joining next round..." -- P12: walked in; in at the start of the next round
	elseif snapshot.phase == "Finished" then
		view.hint = if snapshot.outcome == "Victory"
			then "Victory!"
			elseif
				state.endReason == "OutOfSpells"
			then "Defeat: your party ran out of spells. Bring a bigger deck." -- P15
			elseif state.endReason == "TimeLimit" then "Defeat: the battle ran too long."
			else "Defeat. Try more attack spells in your deck."
	elseif snapshot.phase ~= "Planning" then
		view.hint = "Spells are resolving..."
	elseif mine and mine.health <= 0 then
		view.hint = "You were defeated. Your team fights on."
	elseif mine and mine.exhausted then
		view.hint = if hasWand and not spell
			then "You're out of spells: fight on with your Wand." -- P17
			elseif hasWand then `Choose a target for {spell.displayName}`
			else "You're out of spells: you pass each round." -- P15
	elseif state.submitted or (mine and mine.hasActed) then
		view.hint = waitingFor(state)
		local order = snapshot.turnOrder -- G42: the projected order so far
		if order and #order > 0 then
			view.hint ..= `  Order: {orderText(state, order)}`
		end
	elseif spell and spell.targeting == "AllEnemies" then
		view.hint = `Tap {spell.displayName} again to cast it at every enemy`
	elseif spell and spell.targeting == "AllAllies" then
		view.hint = `Tap {spell.displayName} again to cast it on your whole team`
	elseif spell then
		view.hint = `Choose a target for {spell.displayName}`
	elseif deck and deck.warning == "Empty" then
		view.hint = "Your deck is empty: these are your last cards." -- P15
	elseif deck and deck.warning == "Low" then
		view.hint = `Pick a card, or Pass. Only {string.match(deck.text, "Deck (%d+)")} cards left to draw.` -- P15
	else
		view.hint = "Pick a card, or Pass"
	end
	if view.discardEnabled and spell then
		view.hint ..= " (or Discard it)" -- P15
	end
	return view
end

return table.freeze(BattleState)
