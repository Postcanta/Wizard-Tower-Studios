--!strict
-- Shared combat contracts (T01). Owner: T. Changes need T review and, if breaking, a ProtocolVersion bump.
-- Types describe what crosses the client/server boundary. Server-only rules and data never live here.

-- Lifecycle: Idle > Setup > Planning > Resolve > EndRound > (Planning | Finished) > Cleanup
export type Phase = "Idle" | "Setup" | "Planning" | "Resolve" | "EndRound" | "Finished" | "Cleanup"
export type Team = "Players" | "Enemies"
export type ParticipantKind = "Player" | "Enemy"
export type Outcome = "Victory" | "Defeat"
export type StatusKind =
	"Burn"
	| "Shield"
	| "Freeze"
	| "Charm"
	| "Weakness"
	| "Mark"
	| "Taunt"
	| "Reflect"
	| "Regen"
	| "Interrupt" -- G29: Freeze, Charm, Weakness. G36: Mark. G37: Taunt. G38: Reflect. G41: Regen. G43: Interrupt
	| "Bond" -- P5: Life Bond (amount: percent shared; StatusTick amount: damage taken for the ally)
	| "Focused" -- P14: the next interrupt on it is shrugged off (turnsLeft rounds); StatusTick: it just did
	| "Vitality" -- P5: Verdant charges (amount: charges now; StatusTick amount: charges spent)
	| "Guarded" -- P9: a Colossus in its Guard stance (amount: percent less damage taken)
	| "Storm" -- P9: its storm (amount: charge now; StatusTick: the storm breaks loose)
	| "Vulnerable" -- P9: takes amount percent more damage (and can't act)
	| "Hasted" -- G42: acts `amount` initiative earlier (turnsLeft rounds)
	| "Delayed" -- G42: acts `amount` initiative later (turnsLeft rounds)
	| "Momentum" -- P6: Zephyr charges (amount: charges now; StatusTick amount: charges spent)
	| "Evade" -- P6: Wind Veil (amount 0, turnsLeft; StatusTick: an attack missed)
	| "Deflect" -- P6: Deflection (amount 0, turnsLeft; StatusTick: an attack was thrown aside)
export type ReactionKind =
	"ThermalShatter"
	| "Overcharge"
	| "Stormguard"
	| "LivingBastion"
	| "Wildfire"
	| "Thunderstorm"
	| "SecondWind" -- G40, P7, P7b (ReactionConfig)

-- Opaque server-assigned ids. CardInstanceIds are random per battle and must not reveal deck order.
export type BattleId = string
export type ParticipantId = string
export type SpellId = string
export type CardInstanceId = string

-- Client -> server. The server derives the acting participant from the Player; clients never send it.
export type CastIntent = {
	kind: "Cast",
	battleId: BattleId,
	round: number,
	cardId: CardInstanceId,
	targetId: ParticipantId, -- self-targeted spells use the caster's own id
}
export type PassIntent = {
	kind: "Pass",
	battleId: BattleId,
	round: number,
}
export type ActionIntent = CastIntent | PassIntent
export type RematchIntent = {
	kind: "Rematch",
	battleId: BattleId,
}
-- After a fight (phase Finished): leave the arena now instead of waiting out the rematch window (T21).
export type LeaveIntent = {
	kind: "Leave",
	battleId: BattleId,
}
-- P15 (finite decks only): throw a card from the hand onto the discard pile while planning. Not the action.
export type DiscardIntent = {
	kind: "Discard",
	battleId: BattleId,
	round: number,
	cardId: CardInstanceId,
}
export type ClientRequest = ActionIntent | RematchIntent | LeaveIntent | DiscardIntent

-- Why a request was refused. Shape reasons come from CombatValidation; battle reasons from the server battle (T10).
export type RejectReason =
	"NotATable"
	| "BadKind"
	| "UnknownKind"
	| "UnexpectedField"
	| "BadBattleId"
	| "BadRound"
	| "BadCardId"
	| "BadTargetId"
	| "NotInBattle"
	| "WrongBattle"
	| "WrongPhase"
	| "WrongRound"
	| "AlreadyActed"
	| "Defeated"
	| "RateLimited"
	| "NotInHand"
	| "NotEnoughEnergy"
	| "BadTarget"
	| "NoDiscard" -- P15: discarding is off (no finite decks), or that card is the one chosen to cast

-- Server -> the requesting player only, when a request is refused.
export type RejectionNotice = {
	protocolVersion: number,
	battleId: BattleId?, -- nil when the payload had no usable battle id
	reason: RejectReason,
}

export type StatusEffect = {
	kind: StatusKind,
	amount: number, -- Burn: damage per tick. Shield: points remaining. Charm / Weakness / Mark: percent. Freeze, Taunt: 0. Reflect: points left. Regen: healing per tick.
	turnsLeft: number?, -- nil = lasts until used up
	-- P10p, for reaction previews: who put it there (Burn, Delayed; Shield: who added to it last) and, on a Shield,
	-- the school of that spell; on a Burn, whether Wildfire fanned it already.
	sourceId: ParticipantId?,
	school: string?,
	fanned: boolean?,
}

-- P10p: how a reaction counts (ReactionRules.classify): an enemy's, a caster's own setup alone, or a team-up.
export type ReactionCategory = "Solo" | "TeamUp" | "Enemy"

-- P10p: a player's chosen spell this round, shown to their party while they plan (a player's hand stays private).
export type PlannedCast = { spellId: SpellId, targetId: ParticipantId }

-- Server -> all participants. Public information only.
-- P9: an enemy action shown ahead of time. `charged`: a charged spell going off this round (planned rounds ago).
-- G42: `speed`: its initiative score, only in battles ordered by initiative (above 0 acts before players' ordinary
-- spells, below 0 after them).
export type Telegraph = { spellId: SpellId, targetId: ParticipantId, charged: boolean?, speed: number? }

-- G42: one action in an initiative order: who acts and its score (higher goes first; ties keep players first).
export type TurnSlot = { participantId: ParticipantId, speed: number }

export type ParticipantPublic = {
	id: ParticipantId,
	kind: ParticipantKind,
	team: Team,
	slot: number,
	displayName: string,
	enemyKind: string?, -- enemies: which kind (BattleRules.Enemies id), so the arena shows the right figure (G24)
	school: string?, -- P10h: players: their school, so their seal in the dueling circle glows in its color
	health: number,
	maxHealth: number,
	energy: number,
	statuses: { StatusEffect },
	handCount: number,
	deckCount: number,
	exhausted: boolean?, -- P15: finite decks: no cards left in hand or deck (it passes on its own)
	discardCount: number,
	hasActed: boolean, -- planning only: whether an action was accepted this round
	connected: boolean,
	revived: boolean?, -- G44: already brought back once this battle (can't be again)
	-- P9: enemies during Planning: what they will do this round, in order (their targets can still change if the
	-- target falls or a taunt draws the attack). nil otherwise.
	intents: { Telegraph }?,
	-- P9: a charged spell winding up and the round it lands (shown until it goes off or breaks).
	charging: { spellId: SpellId, targetId: ParticipantId, landsRound: number }?,
	-- P10p: players during Planning: the spell they chose (nil until they choose, or when they passed).
	plan: PlannedCast?,
}

export type BattleSnapshot = {
	protocolVersion: number,
	seq: number, -- increases with every snapshot of this battle; drop older ones
	battleId: BattleId,
	phase: Phase,
	round: number,
	phaseDeadline: number?, -- server time (workspace:GetServerTimeNow()) when the phase ends
	participants: { ParticipantPublic },
	outcome: Outcome?,
	initiative: boolean?, -- G42: this battle is ordered by initiative (not the legacy player-first order)
	finiteDeck: boolean?, -- P15: decks don't reshuffle and players may discard (BattleRules.FiniteDeck)
	-- G42: during Planning, in an initiative battle: the order the actions chosen so far will resolve in.
	turnOrder: { TurnSlot }?,
	circleId: string?, -- P12: the dueling circle (DuelCircles) it is fought in; nil: the Battle Gate's
	joinable: boolean?, -- P12: a players' seal is free and another player may walk in
	joining: { JoiningPlayer }?, -- P12: players who walked in and join at the start of the next round
	spectating: boolean?, -- P12: this copy went to a player watching from nearby (no plans in it, no hand for them)
}

-- P12: a player holding a seal until the next round starts.
export type JoiningPlayer = { userId: number?, displayName: string, slot: number }

-- Server -> owning player only. Never sent to anyone else.
export type CardInHand = {
	cardId: CardInstanceId,
	spellId: SpellId,
	energyCost: number,
	playable: boolean, -- server's view; the server still validates every cast
}

export type PrivateHandSnapshot = {
	protocolVersion: number,
	seq: number,
	battleId: BattleId,
	participantId: ParticipantId,
	round: number,
	cards: { CardInHand },
	-- P15, finite decks: every spell in the fight's deck, with its copies still in the draw pile, in hand, and used
	-- (cast, fizzled or discarded). Sorted by spell id.
	pile: { PileEntry }?,
	-- P17: with the wand (BattleRules.Wand): its attack's spell id. Cast as the card BattleRules.Wand.CardId.
	wand: SpellId?,
}

export type PileEntry = { spellId: SpellId, deck: number, hand: number, used: number }

-- Server -> all participants, in resolution order. Presentation only: never drives outcomes.
export type PresentationEvent =
	{ kind: "PhaseChanged", phase: Phase, round: number, deadline: number? }
	| { kind: "SpellCast", casterId: ParticipantId, spellId: SpellId, targetId: ParticipantId }
	| { kind: "Passed", participantId: ParticipantId }
	| {
		kind: "Damage",
		sourceId: ParticipantId?,
		targetId: ParticipantId,
		amount: number, -- health lost
		absorbed: number, -- blocked by shield
		spellId: SpellId?,
		reaction: ReactionKind?, -- G40: damage from a reaction (no spellId)
	}
	| { kind: "ShieldGained", targetId: ParticipantId, amount: number }
	| { kind: "Healed", sourceId: ParticipantId?, targetId: ParticipantId, amount: number, spellId: SpellId? } -- G29
	-- G41: StatusTick Regen (amount per tick) at the end of a round is followed by a Healed event with no spellId.
	-- StatusApplied with status Freeze and turns 0: the target shrugged it off (still resting from the last freeze).
	-- StatusTick with status Freeze: the target is frozen and loses this turn (G29).
	-- G43: StatusApplied Interrupt (turns 1, or 0 when shrugged off like a freeze) and StatusTick Interrupt (its next
	-- action this round fizzled; P14: its card and energy are spent and it does nothing else).
	-- StatusTick with status Mark: the target's mark (trap, G36) went off; the next Damage event to it is amount% bigger.
	-- StatusTick with status Reflect (G38): the target sent amount back; a Damage event to the attacker follows (sourceId =
	-- the reflector, no spellId). Damage with no spellId and no sourceId is a burn.
	| { kind: "StatusApplied", targetId: ParticipantId, status: StatusKind, amount: number, turns: number? }
	| { kind: "StatusTick", targetId: ParticipantId, status: StatusKind, amount: number, spellId: string? } -- P13: spellId on an Interrupt tick: the spell that fizzled
	-- G35: a dispel broke the target's shield (points removed) and boost (percent removed); 0 = it had none.
	| { kind: "Dispelled", targetId: ParticipantId, shield: number, charm: number }
	-- P9: a boss entered a phase (BattleRules.BossPhase; `phase` counts from 1 after the opening).
	| { kind: "BossPhase", participantId: ParticipantId, phase: number, name: string }
	-- P9: an enemy called in another (it is in the next snapshot, and falls when its summoner does).
	| { kind: "Summoned", participantId: ParticipantId, sourceId: ParticipantId, enemyKind: string }
	| { kind: "Joined", participantId: ParticipantId } -- P12: a player who walked in takes their seal
	| { kind: "Reinforced", participantId: ParticipantId, enemyKind: string } -- P12: an enemy comes in with them
	-- P9: a charged spell was paid and winds up; it lands in `landsRound` (as a SpellCast then) unless broken first.
	| { kind: "ChargeStarted", casterId: ParticipantId, spellId: SpellId, targetId: ParticipantId, landsRound: number }
	-- P9: a freeze or an interrupt broke the charge before it went off; the spell is lost.
	| { kind: "ChargeBroken", casterId: ParticipantId, spellId: SpellId, reason: "Freeze" | "Interrupt" }
	-- G42: in an initiative battle, the order this round resolves in (first event after PhaseChanged Resolve).
	| { kind: "TurnOrder", slots: { TurnSlot } }
	-- P9: a cleanse removed `burns` burns, `weakness` percent of weakness and (`freeze`) a freeze still to come.
	| {
		kind: "Cleansed",
		sourceId: ParticipantId,
		targetId: ParticipantId,
		burns: number,
		weakness: number,
		freeze: boolean,
		delay: number?, -- G42: initiative delay removed (nil or 0: none)
	}
	-- G39: energy given by a spell (amount actually gained, after the cap; 0 = already full).
	| { kind: "EnergyGained", targetId: ParticipantId, amount: number }
	-- G40: a reaction went off on the target (sourceId: whose spell set it off). ThermalShatter: a Glacier hit on a
	-- burning target ends its burns; a Damage event with `reaction` follows (amount 0 if the burns had nothing left).
	| {
		kind: "Reaction",
		reaction: ReactionKind,
		sourceId: ParticipantId,
		targetId: ParticipantId,
		category: ReactionCategory?, -- P10p
		partners: { ParticipantId }?, -- P10p: who set it up, other than the source
	}
	-- G44: a fallen participant was brought back with `health`; its old statuses are gone.
	| { kind: "Revived", sourceId: ParticipantId, targetId: ParticipantId, health: number }
	| { kind: "Defeated", participantId: ParticipantId }
	| { kind: "BattleEnded", outcome: Outcome, reason: ("OutOfSpells" | "TimeLimit")? } -- P15: why, if not a knockout

export type PresentationBatch = {
	protocolVersion: number,
	seq: number,
	battleId: BattleId,
	round: number,
	events: { PresentationEvent },
}

local CombatTypes = {}

CombatTypes.ProtocolVersion = 1

CombatTypes.Phases = table.freeze({
	"Idle",
	"Setup",
	"Planning",
	"Resolve",
	"EndRound",
	"Finished",
	"Cleanup",
} :: { Phase })

-- RemoteEvent names. T11 creates them under ReplicatedStorage.Remotes.
CombatTypes.Remotes = table.freeze({
	Request = "Combat_Request", -- client -> server: ClientRequest
	Snapshot = "Combat_Snapshot", -- server -> participants: BattleSnapshot
	PrivateHand = "Combat_PrivateHand", -- server -> owner: PrivateHandSnapshot
	Presentation = "Combat_Presentation", -- server -> participants: PresentationBatch
	Rejected = "Combat_Rejected", -- server -> requester: RejectionNotice
})

CombatTypes.Limits = table.freeze({
	MaxIdLength = 64,
	MaxRound = 500,
	MaxRequestFields = 8,
})

return table.freeze(CombatTypes)
