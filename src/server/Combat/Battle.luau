--!strict
-- Battle state machine (T10). Owner: T. Pure Luau: no Instances or services, so it runs in tests.
--
-- Lifecycle: Idle > Setup > Planning > Resolve > EndRound > (Planning | Finished) > Cleanup
--   * Planning lasts until every connected, living player has an accepted action, or the deadline passes.
--     Players with no action (timed out or disconnected) pass.
--   * Resolve runs players in slot order, then enemies in slot order. A participant defeated earlier in the round
--     does not act. Resolution stops as soon as one side is wiped out.
--   * EndRound applies end-of-round effects (burns), then decides Victory / Defeat / next round. Defeat is when no
--     player who is still connected is standing (a disconnected player can't be attacked, so they can't win it alone).
--   * Finished waits for every connected player to ask for a rematch (then restarts) or for the rematch window to
--     close (then cleans up).
--
-- Gameplay (decks, energy, spell effects, enemy AI) comes from a Rules object (G10), so this module only owns
-- order, timing, validation of who may act, and what gets sent to whom. Time and randomness are injected.
-- T11 wires the callbacks to RemoteEvents and calls Battle.tick from a heartbeat.

local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local Equipment = require("@game/ReplicatedStorage/Shared/Progression/Equipment")

type ActionIntent = CombatTypes.ActionIntent
-- P9: what a participant does this round, server side: a client intent, or an enemy releasing a charged spell (never
-- sent by clients; CombatValidation only accepts Cast and Pass).
export type ReleaseAction = { kind: "Release", battleId: string, round: number }
export type ServerAction = ActionIntent | ReleaseAction
-- P9: a charged spell winding up: paid and telegraphed, it lands in `round` (CombatRules.resolveRelease).
export type Charging = { spellId: string, targetId: string, round: number }
type CastIntent = CombatTypes.CastIntent
type ClientRequest = CombatTypes.ClientRequest
type RejectReason = CombatTypes.RejectReason
type PresentationEvent = CombatTypes.PresentationEvent
type BattleSnapshot = CombatTypes.BattleSnapshot
type PrivateHandSnapshot = CombatTypes.PrivateHandSnapshot
type PresentationBatch = CombatTypes.PresentationBatch
type Phase = CombatTypes.Phase
type Team = CombatTypes.Team
type Outcome = CombatTypes.Outcome

export type Card = { cardId: string, spellId: string }
-- casterId: for the per-caster limit (G25); fanned: a Wildfire already raised it (P7b, once per burn)
export type Burn = { damagePerTurn: number, turnsLeft: number, casterId: string?, fanned: boolean? }
export type Regen = { healPerTurn: number, turnsLeft: number } -- G41
-- P5: Life Bond: `percent` of the spell damage this participant takes goes to `casterId` instead, through `untilRound`.
export type Bond = { casterId: string, percent: number, untilRound: number }
-- G42: a Haste or Delay: `amount` initiative from round `fromRound` through `untilRound`.
export type Tempo = { amount: number, fromRound: number, untilRound: number, casterId: string? } -- casterId: P7b

-- Server-side participant state. Only Battle.snapshot / Battle.privateHand decide what leaves the server.
export type Participant = {
	id: string,
	kind: CombatTypes.ParticipantKind,
	team: Team,
	slot: number,
	displayName: string,
	userId: number?,
	health: number,
	maxHealth: number,
	energy: number,
	shield: number,
	shieldSchool: string?, -- P7: the school of the last spell that gave it a shield (nil once the shield is gone)
	shieldCasterId: string?, -- P7: who cast that spell (reactions need someone else's shield)
	burns: { Burn },
	-- G29 statuses (BattleRules): the round this participant loses its turn to a freeze (nil: never frozen), the round
	-- the "frozen" event was last sent, and the percent on its next damaging spell (0: none).
	frozenRound: number?,
	frozenShown: number?,
	charm: number,
	weakness: number,
	mark: number, -- G36: a trap: the next spell damage it takes is this percent bigger (0: none)
	tauntRound: number?, -- G37: the last round its taunt holds (enemies' single-target attacks must hit it); nil: none
	reflect: number, -- G38: damage it can still send back (BattleRules.ReflectPercent of each spell hit); 0: none
	regen: Regen?, -- G41: healing at the end of each round (one at a time); nil: none
	bond: Bond?, -- P5: Life Bond on it (one at a time); nil: none
	vitality: number, -- P5: Verdant charges (BattleRules.Vitality), 0 to Max
	haste: Tempo?, -- G42: acts earlier (initiative); nil: none
	delay: Tempo?, -- G42: acts later (initiative); nil: none
	momentum: number, -- P6: Zephyr charges (BattleRules.Momentum), 0 to Max
	evadeRound: number?, -- P6: Wind Veil: the last round the next eligible enemy spell at it misses; nil: none
	deflectRound: number?, -- P6: Deflection: the last round the next eligible enemy spell at it is thrown aside
	wardRestRound: number?, -- P6: the last round a new ward on it is shrugged off (BattleRules.WardRestRounds)
	-- G43: the round an interrupt cost it an action (counts with freezes for the rest rule), and the round it was used.
	interruptRound: number?,
	interruptShown: number?,
	cooldowns: { [string]: number }?, -- P14: an enemy's spell id -> the first round it can plan it again
	focusedRound: number?, -- P14: Focused: the last round the next interrupt on it is shrugged off
	deck: { Card },
	hand: { Card },
	discard: { Card },
	connected: boolean,
	defeated: boolean, -- Defeated event already sent
	revived: boolean, -- G44: brought back once this battle (never again)
	actions: { ServerAction }, -- accepted this round (players: at most one); enemies: planned at the round's start (P9)
	charging: Charging?, -- P9: a charged spell winding up (enemies); nil: none
	summonerId: string?, -- P9: the enemy that called it in (it falls when that one does)
	storm: number?, -- P9: the Colossus's storm charge (BattleRules.Storm)
	vulnerableRound: number?, -- P9: Vulnerable through this round (nil: never)
	bossPhase: number?, -- P9: bosses: the last phase started (nil: the opening)
	initiative: number?, -- P9: character initiative modifier (Initiative; G42: from its enemy kind)
	requestTimes: { number },
	wantsRematch: boolean,
	loadout: Loadout?, -- players: what they bring from their profile (T20)
	enemyKind: string?, -- enemies: their BattleRules.Enemies id (nil: the Hollow Sentinel)
	joinedRound: number?, -- P12: players who walked in mid-battle: the round they joined in (their first energy)
	reinforcement: boolean?, -- P12: an enemy that came in when a player joined (it stays for rematches)
}

export type Rules = {
	-- Fresh battle (also on rematch): set health, energy, decks and hands. Shields, burns and piles start empty.
	setup: (battle: Battle) -> (),
	-- P12: a player walked in and joins now (start of a round, before startRound): set them up, grow the enemies the
	-- way a party of this size starts (health added, not reset; actions), and bring in `reinforcements` (enemy kinds)
	-- while enemy seals are free. Returns events to show. Battles whose rules have none can't be joined.
	join: ((battle: Battle, player: Participant, reinforcements: { string }) -> { PresentationEvent })?,
	-- Start of each round: energy gain, draws. Returns events to show.
	startRound: (battle: Battle) -> { PresentationEvent },
	-- Can this caster cast this card at this target right now? nil = yes.
	checkCast: (battle: Battle, caster: Participant, intent: CastIntent) -> RejectReason?,
	-- Enemy AI: the enemy's actions for this round, in order.
	chooseEnemyActions: (battle: Battle, enemy: Participant) -> { ServerAction },
	-- P9: an enemy's charged spell goes off (or is broken). Optional: rules without charges leave it out.
	resolveRelease: ((battle: Battle, caster: Participant) -> { PresentationEvent })?,
	-- P9: the order actions resolve in this round. Optional: without it, each participant in turn order (players
	-- first), each one's actions in order. Must be deterministic.
	orderActions: ((battle: Battle) -> { { actor: Participant, action: ServerAction } })?,
	-- G42: an action's initiative score when this battle orders by initiative (shown on telegraphs); nil: not ordered.
	actionSpeed: ((battle: Battle, actor: Participant, action: ServerAction) -> number?)?,
	-- G42: whether this battle is ordered by initiative (shown to clients with the projected order).
	initiativeOn: ((battle: Battle) -> boolean)?,
	-- Apply one cast (pay energy, move the card, apply effects). Must cope with a target defeated earlier this
	-- round (retarget or skip).
	resolveCast: (battle: Battle, caster: Participant, intent: CastIntent) -> { PresentationEvent },
	-- End of round: burns tick, statuses expire.
	endRound: (battle: Battle) -> { PresentationEvent },
	cardCost: (spellId: string) -> number,
}

export type Callbacks = {
	snapshot: (snapshot: BattleSnapshot) -> (), -- to every player in the battle
	hand: (participantId: string, hand: PrivateHandSnapshot) -> (), -- to that player only
	presentation: (batch: PresentationBatch) -> (), -- to every player in the battle
	finished: ((outcome: Outcome) -> ())?, -- rewards hook (P2)
	cleanup: (() -> ())?, -- free the arena, return players to the world
	joinsDropped: ((dropped: { PendingJoin }) -> ())?, -- P12: the battle ended before these players joined
}

-- What a player brings into battle from their saved profile (T20). Missing fields use the prototype defaults.
export type Loadout = {
	deck: { [string]: number }?, -- spell id -> copies; nil or empty: the prototype deck
	bonusHealth: number?, -- added to max health (equipment and levels, G26)
	bonusPower: number?, -- percent added to spell damage (equipment)
	bonusEnergy: number?, -- added to starting energy in round 1 (levels, G26)
	school: string?, -- P10h: shown only (the color of the player's seal in the arena); never changes the fight
	-- P17: when finite decks are on, whether this player's deck is finite (ProgressionConfig.FiniteDeck.FromLevel:
	-- false below it, so new players keep reshuffling decks). nil: finite.
	finiteDeck: boolean?,
	wand: string?, -- P17: the equipped wand's item id (Equipment.wand: nil or a wand with no combat row is the default)
	deckItem: string?, -- P17: the equipped deck's id (Equipment.deck), for later; nil: the default
}

export type PlayerSpec = { id: string, userId: number?, displayName: string, loadout: Loadout? }
export type EnemySpec = { id: string, displayName: string, kind: string? } -- kind: a BattleRules.Enemies id (G24)

export type Config = {
	battleId: string,
	players: { PlayerSpec },
	enemies: { EnemySpec },
	rules: Rules,
	callbacks: Callbacks,
	clock: () -> number, -- seconds; use server time so deadlines mean the same on clients
	rng: ((min: number, max: number) -> number)?, -- inclusive integer; defaults to math.random
	planningSeconds: number?,
	rematchSeconds: number?,
	maxRounds: number?,
	rateLimitCount: number?, -- requests allowed per player per rateLimitWindow seconds
	rateLimitWindow: number?,
	initiative: boolean?, -- G42: opt this battle in to (or out of) initiative order
	finiteDeck: boolean?, -- P15: opt this battle in to (or out of) finite decks
	wand: boolean?, -- P17: opt this battle in to (or out of) the wand (BattleRules.Wand)
	circleId: string?, -- P12: the dueling circle it is fought in (DuelCircles), sent in snapshots
	joinable: boolean?, -- P12: players may walk in mid-battle (needs Rules.join)
	reinforcements: { string }?, -- P12: enemy kinds that come in with each player who joins (the encounter's)
	-- U23: how long clients take to play these events (spell effects). Added to the next deadline, so the planning
	-- timer and the rematch window only start once the round has been shown. Defaults to 0.
	playbackSeconds: ((events: { PresentationEvent }) -> number)?,
}

export type Battle = {
	id: string,
	phase: Phase,
	round: number,
	deadline: number?,
	shownUntil: number?, -- P5: when clients finish showing everything sent so far (U23); the next timer starts after it
	outcome: Outcome?,
	seq: number,
	order: { Participant }, -- players by slot, then enemies by slot
	byId: { [string]: Participant },
	rules: Rules,
	callbacks: Callbacks,
	clock: () -> number,
	rng: (min: number, max: number) -> number,
	planningSeconds: number,
	rematchSeconds: number,
	maxRounds: number,
	rateLimitCount: number,
	rateLimitWindow: number,
	playbackSeconds: (events: { PresentationEvent }) -> number,
	usedCardIds: { [string]: boolean },
	initiative: boolean?, -- G42: this battle orders actions by initiative (nil: BattleRules.Initiative.Enabled)
	finiteDeck: boolean?, -- P15: decks don't reshuffle (nil: BattleRules.FiniteDeck.Enabled)
	wand: boolean?, -- P17: players have the wand (nil: BattleRules.Wand.Enabled)
	exhaustedSince: number?, -- P15: the first round of the current run of rounds every player started out of cards
	circleId: string?, -- P12
	joinable: boolean, -- P12
	reinforcements: { string }, -- P12
	pending: { PendingJoin }, -- P12: players who walked in, joining at the start of the next round (their seal held)
}

-- P12: a player waiting to join at the next round's start.
export type PendingJoin = { spec: PlayerSpec, slot: number, since: number }

local Battle = {}

Battle.DefaultRematchSeconds = 60
Battle.DefaultRateLimitCount = 6
Battle.DefaultRateLimitWindow = 2

local function newParticipant(
	id: string,
	kind: CombatTypes.ParticipantKind,
	team: Team,
	slot: number,
	displayName: string,
	userId: number?
): Participant
	return {
		id = id,
		kind = kind,
		team = team,
		slot = slot,
		displayName = displayName,
		userId = userId,
		health = 0,
		maxHealth = 0,
		energy = 0,
		shield = 0,
		burns = {},
		charm = 0,
		weakness = 0,
		mark = 0,
		reflect = 0,
		vitality = 0,
		momentum = 0,
		deck = {},
		hand = {},
		discard = {},
		connected = true,
		defeated = false,
		revived = false,
		actions = {},
		requestTimes = {},
		wantsRematch = false,
		loadout = nil,
		enemyKind = nil,
	}
end

function Battle.new(config: Config): Battle
	-- P17: finite decks only if someone's deck is finite: a battle of players below FiniteDeck.FromLevel is played as
	-- today (reshuffling decks, the usual round limit).
	local finite = if config.finiteDeck ~= nil then config.finiteDeck else BattleRules.FiniteDeck.Enabled
	if finite then
		local anyone = false
		for _, spec in config.players do
			anyone = anyone or not (spec.loadout and spec.loadout.finiteDeck == false)
		end
		finite = anyone
	end
	assert(#config.players >= 1 and #config.players <= BattleRules.MaxPlayers, "player count out of range")
	assert(#config.enemies >= 1, "a battle needs an enemy")
	local battle: Battle = {
		id = config.battleId,
		phase = "Idle",
		round = 0,
		deadline = nil,
		outcome = nil,
		seq = 0,
		order = {},
		byId = {},
		rules = config.rules,
		callbacks = config.callbacks,
		clock = config.clock,
		rng = config.rng or math.random,
		planningSeconds = config.planningSeconds or BattleRules.PlanningSeconds,
		rematchSeconds = config.rematchSeconds or Battle.DefaultRematchSeconds,
		-- P15: with finite decks the round limit is only a backstop.
		maxRounds = config.maxRounds or (if finite then BattleRules.FiniteDeck.SafetyRounds else BattleRules.MaxRounds),
		rateLimitCount = config.rateLimitCount or Battle.DefaultRateLimitCount,
		rateLimitWindow = config.rateLimitWindow or Battle.DefaultRateLimitWindow,
		playbackSeconds = config.playbackSeconds or function()
			return 0
		end,
		usedCardIds = {},
		initiative = config.initiative,
		finiteDeck = finite, -- P17: decided above
		wand = config.wand,
		circleId = config.circleId,
		joinable = config.joinable == true and config.rules.join ~= nil,
		reinforcements = config.reinforcements or {},
		pending = {},
	}
	local function add(participant: Participant)
		assert(not battle.byId[participant.id], `duplicate participant id {participant.id}`)
		battle.byId[participant.id] = participant
		table.insert(battle.order, participant)
	end
	for slot, spec in config.players do
		local participant = newParticipant(spec.id, "Player", "Players", slot, spec.displayName, spec.userId)
		participant.loadout = spec.loadout
		add(participant)
	end
	for slot, spec in config.enemies do
		local participant = newParticipant(spec.id, "Enemy", "Enemies", slot, spec.displayName, nil)
		participant.enemyKind = spec.kind
		add(participant)
	end
	return battle
end

-- Helpers for Rules ---------------------------------------------------------------------------------------------

-- P9: adds an enemy of `kindId` called in by `summoner`, in the next free enemy slot (nil when there is none). The
-- rules set up its health, deck and energy; it plans and acts from the next planning on.
function Battle.summon(battle: Battle, summoner: Participant, kindId: string, displayName: string): Participant?
	local count = 0
	for _, p in battle.order do
		if p.team == "Enemies" then
			count += 1
		end
	end
	if count >= BattleRules.MaxEnemies then
		return nil
	end
	local id = `E{count + 1}`
	if battle.byId[id] then
		return nil
	end
	local participant = newParticipant(id, "Enemy", "Enemies", count + 1, displayName, nil)
	participant.enemyKind = kindId
	participant.summonerId = summoner.id
	battle.byId[id] = participant
	table.insert(battle.order, participant)
	return participant
end

-- P12: an enemy that comes in when a player joins (no summoner: it stays when others fall, and for rematches), in
-- the next free enemy seal (nil when there is none: a defeated enemy keeps its seal, so nobody comes back).
function Battle.reinforce(battle: Battle, kindId: string, displayName: string): Participant?
	local count = 0
	for _, p in battle.order do
		if p.team == "Enemies" then
			count += 1
		end
	end
	local id = `E{count + 1}`
	if count >= BattleRules.MaxEnemies or battle.byId[id] then
		return nil
	end
	local participant = newParticipant(id, "Enemy", "Enemies", count + 1, displayName, nil)
	participant.enemyKind = kindId
	participant.reinforcement = true
	battle.byId[id] = participant
	table.insert(battle.order, participant)
	return participant
end

-- P15: whether this battle uses finite decks.
function Battle.finiteDeckOn(battle: Battle): boolean
	if battle.finiteDeck ~= nil then
		return battle.finiteDeck
	end
	return BattleRules.FiniteDeck.Enabled
end

-- P17: whether players have the wand in this battle.
function Battle.wandOn(battle: Battle): boolean
	if battle.wand ~= nil then
		return battle.wand
	end
	return BattleRules.Wand.Enabled
end

-- P17: whether this participant's deck is finite: a player, in a battle with finite decks, at or above the level
-- they start at (Loadout.finiteDeck).
function Battle.finiteFor(battle: Battle, p: Participant): boolean
	return p.kind == "Player" and Battle.finiteDeckOn(battle) and not (p.loadout and p.loadout.finiteDeck == false)
end

-- P17: the wand attack spell this player casts (their wand's, Equipment), or nil without the wand.
function Battle.wandSpell(battle: Battle, p: Participant): string?
	if p.kind ~= "Player" or not Battle.wandOn(battle) then
		return nil
	end
	return Equipment.wand(p.loadout and p.loadout.wand).spellId
end

-- P15: a player with finite decks who has nothing left to cast (no card in hand or deck, nothing charging).
function Battle.exhausted(battle: Battle, p: Participant): boolean
	return Battle.finiteFor(battle, p) and #p.deck == 0 and #p.hand == 0 and p.charging == nil
end

function Battle.participant(battle: Battle, id: string): Participant?
	return battle.byId[id]
end

function Battle.living(battle: Battle, team: Team): { Participant }
	local result = {}
	for _, p in battle.order do
		if p.team == team and p.health > 0 then
			table.insert(result, p)
		end
	end
	return result
end

-- Who can be hit on a team: living, and for players also connected. A player who has disconnected can't be
-- attacked (and their burns pause) until they come back (G21).
function Battle.targetable(battle: Battle, team: Team): { Participant }
	local result = {}
	for _, p in battle.order do
		if p.team == team and p.health > 0 and (p.kind ~= "Player" or p.connected) then
			table.insert(result, p)
		end
	end
	return result
end

-- G37: who on `team` is taunting right now (and can be attacked): enemies' single-target attacks must pick one.
function Battle.taunting(battle: Battle, team: Team): { Participant }
	local result = {}
	for _, p in Battle.targetable(battle, team) do
		if p.tauntRound and p.tauntRound >= battle.round then
			table.insert(result, p)
		end
	end
	return result
end

function Battle.randomInt(battle: Battle, min: number, max: number): number
	return battle.rng(min, max)
end

-- Random, unique card id. Never derived from deck position, so ids reveal nothing about order.
function Battle.newCardId(battle: Battle): string
	for _ = 1, 100 do
		local id = string.format("c-%06x", battle.rng(0, 0xFFFFFF))
		if not battle.usedCardIds[id] then
			battle.usedCardIds[id] = true
			return id
		end
	end
	error("could not make a unique card id")
end

-- Outgoing state ------------------------------------------------------------------------------------------------

local function nextSeq(battle: Battle): number
	battle.seq += 1
	return battle.seq
end

-- P9: an enemy's planned actions as the players see them (passes are left out).
local function telegraphs(battle: Battle, p: Participant): { CombatTypes.Telegraph }
	local result: { CombatTypes.Telegraph } = {}
	local speedOf = battle.rules.actionSpeed
	for _, action in p.actions do
		local speed = if speedOf then speedOf(battle, p, action) else nil -- G42
		if action.kind == "Cast" then
			for _, card in p.hand do
				if card.cardId == action.cardId then
					table.insert(result, { spellId = card.spellId, targetId = action.targetId, speed = speed })
				end
			end
		elseif action.kind == "Release" and p.charging then
			table.insert(
				result,
				{ spellId = p.charging.spellId, targetId = p.charging.targetId, charged = true, speed = speed }
			)
		end
	end
	return result
end

-- G42: the order the actions chosen so far resolve in, with each one's initiative score (nil when not ordered by
-- initiative). Players who haven't chosen yet aren't in it.
local function turnOrder(battle: Battle): { CombatTypes.TurnSlot }?
	local rules = battle.rules
	if not (rules.initiativeOn and rules.initiativeOn(battle) and rules.orderActions and rules.actionSpeed) then
		return nil
	end
	local slots: { CombatTypes.TurnSlot } = {}
	for _, entry in rules.orderActions(battle) do
		if entry.action.kind ~= "Pass" then
			local speed = rules.actionSpeed(battle, entry.actor, entry.action) or 0
			table.insert(slots, { participantId = entry.actor.id, speed = speed })
		end
	end
	return slots
end

-- P10p: a player's chosen spell this round, for their party (the snapshot only ever goes to the battle's players, who
-- are all on one team). Nil until they choose, or when they passed.
local function planned(p: Participant): CombatTypes.PlannedCast?
	for _, action in p.actions do
		if action.kind == "Cast" then
			for _, card in p.hand do
				if card.cardId == action.cardId then
					return { spellId = card.spellId, targetId = action.targetId }
				end
			end
		end
	end
	return nil
end

-- P12: who is waiting to join, for everyone's screens (the seal they hold, the arrival).
local function joiningList(battle: Battle): { CombatTypes.JoiningPlayer }?
	if #battle.pending == 0 then
		return nil
	end
	local list = {}
	for _, join in battle.pending do
		table.insert(list, { userId = join.spec.userId, displayName = join.spec.displayName, slot = join.slot })
	end
	return list
end

-- P12: the players' seals nobody holds (a fallen or disconnected player keeps theirs), lowest first.
function Battle.freeSlots(battle: Battle): { number }
	local taken: { [number]: boolean } = {}
	for _, p in battle.order do
		if p.kind == "Player" then
			taken[p.slot] = true
		end
	end
	for _, join in battle.pending do
		taken[join.slot] = true
	end
	local free = {}
	for slot = 1, BattleRules.MaxPlayers do
		if not taken[slot] then
			table.insert(free, slot)
		end
	end
	return free
end

-- P12: why nobody can join now (nil: they can). Closed: not a joinable battle (the guided one, test rules);
-- Over: it has ended or is ending; Full: every seal is held.
function Battle.canJoin(battle: Battle): ("Closed" | "Over" | "Full")?
	if not battle.joinable then
		return "Closed"
	elseif
		battle.phase ~= "Planning"
		and battle.phase ~= "Resolve"
		and battle.phase ~= "EndRound"
		and battle.phase ~= "Setup"
	then
		return "Over"
	elseif #Battle.freeSlots(battle) == 0 then
		return "Full"
	end
	return nil
end

-- P12: a player walked into the circle. Holds the lowest free seal for them; they join at the start of the next
-- round (never mid-round: nothing chosen or resolving changes). Returns the seal, or nil and why not.
function Battle.queueJoin(battle: Battle, spec: PlayerSpec): (number?, string?)
	local why = Battle.canJoin(battle)
	if why then
		return nil, why
	end
	for _, p in battle.order do
		if p.kind == "Player" and spec.userId ~= nil and p.userId == spec.userId then
			return nil, "AlreadyIn"
		end
	end
	for _, join in battle.pending do
		if spec.userId ~= nil and join.spec.userId == spec.userId then
			return nil, "AlreadyIn"
		end
	end
	local slot = Battle.freeSlots(battle)[1]
	table.insert(battle.pending, { spec = spec, slot = slot, since = battle.clock() })
	battle.callbacks.snapshot(Battle.snapshot(battle))
	return slot, nil
end

-- P12: a waiting player left (disconnected, or the battle closed first). Their seal is free again.
function Battle.cancelJoin(battle: Battle, userId: number): boolean
	for i, join in battle.pending do
		if join.spec.userId == userId then
			table.remove(battle.pending, i)
			if battle.phase ~= "Cleanup" then
				battle.callbacks.snapshot(Battle.snapshot(battle))
			end
			return true
		end
	end
	return false
end

-- P12: the participant id a joiner gets: P and their seal, unless taken (never in practice: ids follow seals).
local function joinerId(battle: Battle, slot: number): string
	local id, n = `P{slot}`, slot
	while battle.byId[id] do
		n += 10
		id = `P{n}`
	end
	return id
end

-- P12: brings in everyone waiting, at the start of a round, before its energy and draws. Players stay in seal
-- order ahead of the enemies (the legacy turn order: players by seal, then enemies).
local function admitJoins(battle: Battle, events: { PresentationEvent })
	local join = battle.rules.join
	if #battle.pending == 0 or not join then
		return
	end
	local waiting = battle.pending
	battle.pending = {}
	for _, entry in waiting do
		local spec = entry.spec
		local p =
			newParticipant(joinerId(battle, entry.slot), "Player", "Players", entry.slot, spec.displayName, spec.userId)
		p.loadout = spec.loadout
		p.joinedRound = battle.round
		battle.byId[p.id] = p
		local players, enemies = {}, {}
		for _, q in battle.order do
			table.insert(if q.kind == "Player" then players else enemies, q)
		end
		table.insert(players, p)
		table.sort(players, function(a, b)
			return a.slot < b.slot
		end)
		table.clear(battle.order)
		table.move(players, 1, #players, 1, battle.order)
		table.move(enemies, 1, #enemies, #battle.order + 1, battle.order)
		table.insert(events, { kind = "Joined", participantId = p.id })
		for _, event in join(battle, p, battle.reinforcements) do
			table.insert(events, event)
		end
	end
end

function Battle.snapshot(battle: Battle): BattleSnapshot
	local participants = {}
	for _, p in battle.order do
		local statuses: { CombatTypes.StatusEffect } = {}
		if p.shield > 0 then
			-- P10p: who added to it last, and with which school (Stormguard, Living Bastion previews).
			table.insert(
				statuses,
				{ kind = "Shield", amount = p.shield, sourceId = p.shieldCasterId, school = p.shieldSchool }
			)
		end
		for _, burn in p.burns do
			table.insert(statuses, {
				kind = "Burn",
				amount = burn.damagePerTurn,
				turnsLeft = burn.turnsLeft,
				sourceId = burn.casterId, -- P10p
				fanned = if burn.fanned then true else nil,
			})
		end
		-- G29: frozen now or next round; charm and weakness waiting for the next damaging spell.
		if p.frozenRound and p.frozenRound >= battle.round then
			table.insert(statuses, { kind = "Freeze", amount = 0, turnsLeft = p.frozenRound - battle.round + 1 })
		end
		if p.charm > 0 then
			table.insert(statuses, { kind = "Charm", amount = p.charm })
		end
		if p.weakness > 0 then
			table.insert(statuses, { kind = "Weakness", amount = p.weakness })
		end
		if p.mark > 0 then
			table.insert(statuses, { kind = "Mark", amount = p.mark }) -- G36
		end
		if p.tauntRound and p.tauntRound >= battle.round then
			table.insert(statuses, { kind = "Taunt", amount = 0, turnsLeft = p.tauntRound - battle.round + 1 }) -- G37
		end
		if p.reflect > 0 then
			table.insert(statuses, { kind = "Reflect", amount = p.reflect }) -- G38
		end
		if p.bond and p.bond.untilRound >= battle.round then
			table.insert(
				statuses,
				{ kind = "Bond", amount = p.bond.percent, turnsLeft = p.bond.untilRound - battle.round + 1 }
			) -- P5
		end
		-- P9: the Colossus's stance, storm and vulnerability.
		local kind = if p.kind == "Enemy" then BattleRules.Enemies[p.enemyKind or ""] else nil
		local vulnerable = p.vulnerableRound and p.vulnerableRound >= battle.round
		if kind and kind.Stances and BattleRules.stanceOf(kind, battle.round) == "Guard" and not vulnerable then
			table.insert(statuses, { kind = "Guarded", amount = kind.Stances.guardPercent })
		end
		if kind and kind.Storm then
			table.insert(statuses, { kind = "Storm", amount = p.storm or 0, turnsLeft = kind.Storm.max })
			if vulnerable then
				table.insert(statuses, {
					kind = "Vulnerable",
					amount = kind.Storm.vulnerablePercent,
					turnsLeft = (p.vulnerableRound :: number) - battle.round + 1,
				})
			end
		end
		if p.vitality > 0 then
			table.insert(statuses, { kind = "Vitality", amount = p.vitality }) -- P5
		end
		if p.focusedRound and p.focusedRound >= battle.round then
			table.insert(statuses, { kind = "Focused", amount = 0, turnsLeft = p.focusedRound - battle.round + 1 }) -- P14
		end
		for _, pair in { { "Hasted", p.haste }, { "Delayed", p.delay } } do -- G42
			local tempo = pair[2] :: Tempo?
			if tempo and tempo.untilRound >= battle.round then
				local turns = tempo.untilRound - math.max(battle.round, tempo.fromRound) + 1
				table.insert(
					statuses,
					{ kind = pair[1] :: any, amount = tempo.amount, turnsLeft = turns, sourceId = tempo.casterId }
				)
			end
		end
		if p.regen then
			table.insert(statuses, { kind = "Regen", amount = p.regen.healPerTurn, turnsLeft = p.regen.turnsLeft }) -- G41
		end
		if p.momentum > 0 then
			table.insert(statuses, { kind = "Momentum", amount = p.momentum }) -- P6
		end
		if p.evadeRound and p.evadeRound >= battle.round then
			table.insert(statuses, { kind = "Evade", amount = 0, turnsLeft = p.evadeRound - battle.round + 1 }) -- P6
		end
		if p.deflectRound and p.deflectRound >= battle.round then
			table.insert(statuses, { kind = "Deflect", amount = 0, turnsLeft = p.deflectRound - battle.round + 1 }) -- P6
		end
		table.insert(participants, {
			id = p.id,
			kind = p.kind,
			team = p.team,
			slot = p.slot,
			displayName = p.displayName,
			enemyKind = p.enemyKind,
			school = if p.kind == "Player" and p.loadout then p.loadout.school else nil, -- P10h
			health = p.health,
			maxHealth = p.maxHealth,
			energy = p.energy,
			statuses = statuses,
			handCount = #p.hand,
			deckCount = #p.deck,
			exhausted = if Battle.exhausted(battle, p) then true else nil, -- P15
			discardCount = #p.discard,
			hasActed = battle.phase == "Planning" and p.kind == "Player" and #p.actions > 0,
			plan = if battle.phase == "Planning" and p.kind == "Player" then planned(p) else nil, -- P10p
			revived = if p.revived then true else nil, -- G44
			connected = p.connected,
			intents = if p.kind == "Enemy" and battle.phase == "Planning" then telegraphs(battle, p) else nil, -- P9
			charging = if p.charging
				then { spellId = p.charging.spellId, targetId = p.charging.targetId, landsRound = p.charging.round }
				else nil,
		})
	end
	return {
		protocolVersion = CombatTypes.ProtocolVersion,
		seq = nextSeq(battle),
		battleId = battle.id,
		phase = battle.phase,
		round = battle.round,
		phaseDeadline = battle.deadline,
		participants = participants,
		outcome = battle.outcome,
		initiative = if battle.rules.initiativeOn and battle.rules.initiativeOn(battle) then true else nil, -- G42
		finiteDeck = if Battle.finiteDeckOn(battle) then true else nil, -- P15
		turnOrder = if battle.phase == "Planning" then turnOrder(battle) else nil, -- G42
		circleId = battle.circleId, -- P12
		joinable = if Battle.canJoin(battle) == nil then true else nil, -- P12: a seal is free and joining is open
		joining = joiningList(battle), -- P12
	}
end

function Battle.privateHand(battle: Battle, participantId: string): PrivateHandSnapshot
	local p = battle.byId[participantId]
	assert(p and p.kind == "Player", "private hands exist only for players")
	local cards = {}
	for _, card in p.hand do
		local cost = battle.rules.cardCost(card.spellId)
		table.insert(cards, {
			cardId = card.cardId,
			spellId = card.spellId,
			energyCost = cost,
			playable = cost <= p.energy,
		})
	end
	local pile: { CombatTypes.PileEntry }? = nil
	if Battle.finiteFor(battle, p) then -- P15 (P17: their deck)
		local bySpell: { [string]: CombatTypes.PileEntry } = {}
		local list: { CombatTypes.PileEntry } = {}
		local function count(cardList: { Card }, field: "deck" | "hand" | "used")
			for _, card in cardList do
				local entry = bySpell[card.spellId]
				if not entry then
					entry = { spellId = card.spellId, deck = 0, hand = 0, used = 0 }
					bySpell[card.spellId] = entry
					table.insert(list, entry)
				end
				entry[field] += 1
			end
		end
		count(p.deck, "deck")
		count(p.hand, "hand")
		count(p.discard, "used")
		table.sort(list, function(a, b)
			return a.spellId < b.spellId
		end)
		pile = list
	end
	return {
		protocolVersion = CombatTypes.ProtocolVersion,
		seq = nextSeq(battle),
		battleId = battle.id,
		participantId = p.id,
		round = battle.round,
		cards = cards,
		pile = pile,
		wand = Battle.wandSpell(battle, p), -- P17
	}
end

local function broadcastState(battle: Battle)
	battle.callbacks.snapshot(Battle.snapshot(battle))
	for _, p in battle.order do
		if p.kind == "Player" and p.connected then
			battle.callbacks.hand(p.id, Battle.privateHand(battle, p.id))
		end
	end
end

local function sendEvents(battle: Battle, events: { PresentationEvent })
	if #events > 0 then
		battle.callbacks.presentation({
			protocolVersion = CombatTypes.ProtocolVersion,
			seq = nextSeq(battle),
			battleId = battle.id,
			round = battle.round,
			events = events,
		})
	end
end

local function append(target: { PresentationEvent }, source: { PresentationEvent })
	for _, event in source do
		table.insert(target, event)
	end
end

-- Flow ----------------------------------------------------------------------------------------------------------

local function connectedPlayers(battle: Battle): { Participant }
	local result = {}
	for _, p in battle.order do
		if p.kind == "Player" and p.connected then
			table.insert(result, p)
		end
	end
	return result
end

local function cleanup(battle: Battle)
	if battle.phase == "Cleanup" then
		return
	end
	battle.phase = "Cleanup"
	battle.deadline = nil
	local onCleanup = battle.callbacks.cleanup
	if onCleanup then
		onCleanup()
	end
end

local function decideOutcome(battle: Battle): Outcome?
	if #Battle.living(battle, "Enemies") == 0 then
		return "Victory"
	elseif #Battle.targetable(battle, "Players") == 0 then -- nobody left standing who is still here
		return "Defeat"
	end
	return nil
end

local function markDefeats(battle: Battle, events: { PresentationEvent })
	for _, p in battle.order do
		if p.health <= 0 and not p.defeated then
			p.defeated = true
			p.health = 0
			table.insert(events, { kind = "Defeated", participantId = p.id })
			-- P9: what it summoned falls with it (summons always come later in the order, so this loop marks them).
			for _, q in battle.order do
				if q.summonerId == p.id then
					q.health = 0
				end
			end
		end
	end
end

-- `shownBefore`: seconds of effects still playing on clients from the round that just ended (U23).
local function startPlanning(battle: Battle, shownBefore: number?)
	battle.round += 1
	for _, p in battle.order do
		table.clear(p.actions)
	end
	battle.phase = "Planning"
	local phaseChanged = { kind = "PhaseChanged", phase = "Planning", round = battle.round, deadline = 0 }
	local events: { PresentationEvent } = { phaseChanged :: PresentationEvent }
	admitJoins(battle, events) -- P12
	append(events, battle.rules.startRound(battle))
	-- P9: enemies commit to this round's actions now, so the snapshot can telegraph them while players plan.
	for _, p in battle.order do
		if p.kind == "Enemy" and p.health > 0 then
			p.actions = battle.rules.chooseEnemyActions(battle, p)
		end
	end
	-- P15: a player out of cards passes on their own. If every connected, living player is out, nobody plans: the round
	-- plays as soon as clients have shown the last one (and counts toward ExhaustedGraceRounds).
	local everyoneOut = false
	if Battle.finiteDeckOn(battle) then
		local anyone = false
		everyoneOut = true
		for _, p in battle.order do
			if p.kind == "Player" and p.health > 0 and p.connected then
				anyone = true
				if Battle.exhausted(battle, p) and not Battle.wandOn(battle) then -- P17: with the wand they fight on
					table.insert(p.actions, { kind = "Pass", battleId = battle.id, round = battle.round })
				else
					everyoneOut = false
				end
			end
		end
		everyoneOut = everyoneOut and anyone
		battle.exhaustedSince = if everyoneOut then battle.exhaustedSince or battle.round else nil
	end
	-- The timer starts once clients have shown the last round and this round's start (burns, U23).
	-- P5: a round can resolve while clients still show the one before (everyone acted at once), so that backlog counts too.
	local backlog = math.max(0, (battle.shownUntil or 0) - battle.clock())
	local shown = battle.clock() + backlog + (shownBefore or 0) + battle.playbackSeconds(events)
	battle.shownUntil = shown
	battle.deadline = if everyoneOut then shown else shown + battle.planningSeconds
	phaseChanged.deadline = battle.deadline :: number
	sendEvents(battle, events)
	broadcastState(battle)
end

local function finish(
	battle: Battle,
	outcome: Outcome,
	events: { PresentationEvent },
	reason: ("OutOfSpells" | "TimeLimit")?
)
	battle.phase = "Finished"
	battle.outcome = outcome
	-- P12: nobody joins a battle that has ended; those still waiting were never in it (no reward).
	local dropped = battle.pending
	battle.pending = {}
	if #dropped > 0 and battle.callbacks.joinsDropped then
		(battle.callbacks.joinsDropped :: any)(dropped)
	end
	for _, p in battle.order do
		p.wantsRematch = false
		table.clear(p.actions)
	end
	table.insert(events, { kind = "BattleEnded", outcome = outcome, reason = reason })
	-- The rematch window opens once clients have shown the final blows (U23).
	local backlog = math.max(0, (battle.shownUntil or 0) - battle.clock()) -- P5: see startPlanning
	battle.shownUntil = battle.clock() + backlog + battle.playbackSeconds(events)
	battle.deadline = battle.shownUntil + battle.rematchSeconds
	sendEvents(battle, events)
	broadcastState(battle)
	local onFinished = battle.callbacks.finished
	if onFinished then
		onFinished(outcome)
	end
end

-- The order without initiative: each participant in turn order (players, then enemies), each one's actions in order.
function Battle.defaultOrder(battle: Battle): { { actor: Participant, action: ServerAction } }
	local result = {}
	for _, actor in battle.order do
		for _, action in actor.actions do
			table.insert(result, { actor = actor, action = action })
		end
	end
	return result
end

local function resolve(battle: Battle)
	battle.phase = "Resolve"
	battle.deadline = nil
	local events: { PresentationEvent } = { { kind = "PhaseChanged", phase = "Resolve", round = battle.round } }

	-- Players who never acted pass; enemies planned at the round's start (P9), or now if they somehow have nothing.
	for _, p in battle.order do
		if p.health > 0 and #p.actions == 0 then
			if p.kind == "Player" then
				table.insert(p.actions, { kind = "Pass", battleId = battle.id, round = battle.round })
			else
				p.actions = battle.rules.chooseEnemyActions(battle, p)
			end
		end
	end

	local outcome: Outcome? = nil
	local ordered = if battle.rules.orderActions then battle.rules.orderActions(battle) else Battle.defaultOrder(battle)
	local slots = turnOrder(battle) -- G42: the order this round resolves in, for the log
	if slots then
		table.insert(events, { kind = "TurnOrder", slots = slots })
	end
	for _, entry in ordered do
		local actor, action = entry.actor, entry.action
		if outcome then
			break
		end
		if actor.health > 0 then
			if action.kind == "Pass" then
				table.insert(events, { kind = "Passed", participantId = actor.id })
			elseif action.kind == "Release" then
				local release = battle.rules.resolveRelease
				if release then
					append(events, release(battle, actor))
				end
			else
				append(events, battle.rules.resolveCast(battle, actor, action))
			end
			markDefeats(battle, events)
			outcome = decideOutcome(battle)
		end
	end

	battle.phase = "EndRound"
	table.insert(events, { kind = "PhaseChanged", phase = "EndRound", round = battle.round })
	if not outcome then
		append(events, battle.rules.endRound(battle))
		markDefeats(battle, events)
		outcome = decideOutcome(battle)
	end
	local reason: ("OutOfSpells" | "TimeLimit")? = nil
	local grace = BattleRules.FiniteDeck.ExhaustedGraceRounds
	if not outcome and battle.exhaustedSince and grace and battle.round - battle.exhaustedSince + 1 >= grace then
		outcome, reason = "Defeat", "OutOfSpells" -- P15: every player out of cards
	end
	if not outcome and battle.round >= battle.maxRounds then
		outcome = "Defeat"
		reason = if Battle.finiteDeckOn(battle) then "TimeLimit" else nil -- P15: the backstop
	end

	if outcome then
		finish(battle, outcome, events, reason)
	else
		sendEvents(battle, events)
		startPlanning(battle, battle.playbackSeconds(events))
	end
end

-- Resolve as soon as every connected, living player has acted.
local function resolveIfReady(battle: Battle)
	if battle.phase ~= "Planning" then
		return
	end
	for _, p in battle.order do
		if p.kind == "Player" and p.health > 0 and p.connected and #p.actions == 0 then
			return
		end
	end
	resolve(battle)
end

local function restart(battle: Battle)
	battle.outcome = nil
	battle.round = 0
	battle.exhaustedSince = nil -- P15
	table.clear(battle.usedCardIds)
	-- P9: a rematch starts with the enemies it began with: summons go, bosses start from the opening phase.
	for i = #battle.order, 1, -1 do
		local p = battle.order[i]
		if p.summonerId then
			battle.byId[p.id] = nil
			table.remove(battle.order, i)
		end
	end
	for _, p in battle.order do
		p.bossPhase = nil
		p.storm, p.vulnerableRound = nil, nil -- P9
		p.shield = 0
		p.shieldSchool, p.shieldCasterId = nil, nil
		p.charm = 0
		p.weakness = 0
		p.mark = 0
		p.tauntRound = nil
		p.reflect = 0
		p.regen = nil
		p.bond = nil
		p.vitality = 0
		p.charging = nil -- P9
		p.haste, p.delay = nil, nil -- G42
		p.momentum, p.evadeRound, p.deflectRound, p.wardRestRound = 0, nil, nil, nil -- P6
		p.interruptRound = nil
		p.interruptShown = nil
		p.cooldowns = nil -- P14
		p.focusedRound = nil
		p.frozenRound = nil
		p.frozenShown = nil
		p.energy = 0
		p.defeated = false
		p.revived = false
		p.wantsRematch = false
		table.clear(p.burns)
		table.clear(p.deck)
		table.clear(p.hand)
		table.clear(p.discard)
		table.clear(p.actions)
	end
	battle.phase = "Setup"
	battle.rules.setup(battle)
	startPlanning(battle)
end

-- Public API ----------------------------------------------------------------------------------------------------

function Battle.start(battle: Battle)
	assert(battle.phase == "Idle", "battle already started")
	battle.phase = "Setup"
	battle.rules.setup(battle)
	startPlanning(battle)
end

-- A request from a player, already shape-checked by CombatValidation. Returns nil if accepted, else the reason.
function Battle.submit(battle: Battle, participantId: string, request: ClientRequest): RejectReason?
	local p = battle.byId[participantId]
	if not p or p.kind ~= "Player" then
		return "NotInBattle"
	end

	-- P10a: a Leave comes before the rate limit. BattleHub has already freed the leaver's seat, so refusing it here
	-- would leave a player the battle still counts (blocking the others' rematch) whom nothing can reach.
	if request.kind == "Leave" and request.battleId == battle.id then
		-- Only once the fight is over. The leaver stops counting for the rematch (like a disconnect, so a rematch
		-- the others already asked for starts now); BattleHub frees their seat so they can't be brought back.
		if battle.phase ~= "Finished" then
			return "WrongPhase"
		end
		p.wantsRematch = false
		Battle.setConnected(battle, participantId, false)
		return nil
	end

	local now = battle.clock()
	local times = p.requestTimes
	while #times > 0 and now - times[1] >= battle.rateLimitWindow do
		table.remove(times, 1)
	end
	if #times >= battle.rateLimitCount then
		return "RateLimited"
	end
	table.insert(times, now)

	if request.battleId ~= battle.id then
		return "WrongBattle"
	end

	if request.kind == "Rematch" then
		if battle.phase ~= "Finished" then
			return "WrongPhase"
		end
		p.wantsRematch = true
		for _, other in connectedPlayers(battle) do
			if not other.wantsRematch then
				battle.callbacks.snapshot(Battle.snapshot(battle))
				return nil
			end
		end
		restart(battle)
		return nil
	end

	if battle.phase ~= "Planning" then
		return "WrongPhase"
	end
	if request.round ~= battle.round then
		return "WrongRound"
	end
	if p.health <= 0 then
		return "Defeated"
	end
	if request.kind == "Discard" then
		-- P15: free while planning, before or after acting, but not the card chosen to cast.
		if not Battle.finiteFor(battle, p) then
			return "NoDiscard"
		end
		local chosen = p.actions[1]
		if chosen and chosen.kind == "Cast" and chosen.cardId == request.cardId then
			return "NoDiscard"
		end
		for index, card in p.hand do
			if card.cardId == request.cardId then
				table.insert(p.discard, table.remove(p.hand, index) :: Card)
				if #p.actions == 0 and Battle.exhausted(battle, p) and not Battle.wandOn(battle) then
					table.insert(p.actions, { kind = "Pass", battleId = battle.id, round = battle.round })
				end
				battle.callbacks.snapshot(Battle.snapshot(battle))
				battle.callbacks.hand(p.id, Battle.privateHand(battle, p.id))
				resolveIfReady(battle)
				return nil
			end
		end
		return "NotInHand"
	end
	if #p.actions > 0 then
		return "AlreadyActed"
	end
	if request.kind == "Cast" then
		local reason = battle.rules.checkCast(battle, p, request)
		if reason then
			return reason
		end
	end

	table.insert(p.actions, request)
	battle.callbacks.snapshot(Battle.snapshot(battle))
	resolveIfReady(battle)
	return nil
end

-- Call regularly (e.g. every heartbeat). Handles planning timeouts and the rematch window.
function Battle.tick(battle: Battle)
	local deadline = battle.deadline
	if not deadline or battle.clock() < deadline then
		return
	end
	if battle.phase == "Planning" then
		resolve(battle)
	elseif battle.phase == "Finished" then
		cleanup(battle)
	end
end

-- Player left or rejoined. Disconnected players pass; if nobody is left, the battle ends.
function Battle.setConnected(battle: Battle, participantId: string, connected: boolean)
	local p = battle.byId[participantId]
	if not p or p.kind ~= "Player" or p.connected == connected or battle.phase == "Cleanup" then
		return
	end
	p.connected = connected
	if #connectedPlayers(battle) == 0 then
		cleanup(battle)
		return
	end
	if connected then
		battle.callbacks.snapshot(Battle.snapshot(battle))
		battle.callbacks.hand(p.id, Battle.privateHand(battle, p.id))
		return
	end
	battle.callbacks.snapshot(Battle.snapshot(battle))
	if battle.phase == "Planning" then
		resolveIfReady(battle)
	elseif battle.phase == "Finished" then
		-- The leaver no longer blocks a rematch the others already asked for.
		local everyone = true
		for _, other in connectedPlayers(battle) do
			everyone = everyone and other.wantsRematch
		end
		if everyone then
			restart(battle)
		end
	end
end

-- End the battle now (server shutdown, admin, arena reset).
function Battle.destroy(battle: Battle)
	cleanup(battle)
end

return table.freeze(Battle)
