--!strict
-- Mock contract data (T01) so UI (U10) and VFX (A10) can build before the real server exists.
-- Owner: T. Each function returns a fresh copy, safe to mutate. Numbers here are placeholders,
-- not balance values: real spell costs and damage come from the spell config (G00).

local CombatTypes = require("./CombatTypes")

type BattleSnapshot = CombatTypes.BattleSnapshot
type PrivateHandSnapshot = CombatTypes.PrivateHandSnapshot
type PresentationBatch = CombatTypes.PresentationBatch
type ClientRequest = CombatTypes.ClientRequest

local VERSION = CombatTypes.ProtocolVersion
local BATTLE_ID = "fixture-battle-1"
local DEADLINE = 1_800_000_030

local CombatFixtures = {}

CombatFixtures.BattleId = BATTLE_ID

-- The six prototype spells, as placeholders.
CombatFixtures.SpellIds = table.freeze({
	"ember_cinder_bolt",
	"ember_flame_serpent",
	"glacier_frost_lance",
	"glacier_crystal_barrier",
	"tempest_static_strike",
	"tempest_thunder_drake",
})

-- Round 2 planning: two players against one enemy. P2 has already acted; P1 is choosing.
function CombatFixtures.planningSnapshot(): BattleSnapshot
	return {
		protocolVersion = VERSION,
		seq = 7,
		battleId = BATTLE_ID,
		phase = "Planning",
		round = 2,
		phaseDeadline = DEADLINE,
		participants = {
			{
				id = "P1",
				kind = "Player",
				team = "Players",
				slot = 1,
				displayName = "Player One",
				health = 420,
				maxHealth = 500,
				energy = 2,
				statuses = { { kind = "Shield", amount = 60 } },
				handCount = 5,
				deckCount = 12,
				discardCount = 2,
				hasActed = false,
				connected = true,
			},
			{
				id = "P2",
				kind = "Player",
				team = "Players",
				slot = 2,
				displayName = "Player Two",
				health = 500,
				maxHealth = 500,
				energy = 2,
				statuses = {},
				handCount = 5,
				deckCount = 13,
				discardCount = 1,
				hasActed = true,
				connected = true,
			},
			{
				id = "E1",
				kind = "Enemy",
				team = "Enemies",
				slot = 1,
				displayName = "Hollow Sentinel",
				health = 780,
				maxHealth = 1000,
				energy = 2,
				statuses = { { kind = "Burn", amount = 40, turnsLeft = 2 } },
				handCount = 0,
				deckCount = 0,
				discardCount = 0,
				hasActed = false,
				connected = true,
			},
		},
		outcome = nil,
	}
end

function CombatFixtures.finishedSnapshot(outcome: CombatTypes.Outcome): BattleSnapshot
	local snapshot = CombatFixtures.planningSnapshot()
	snapshot.seq = 21
	snapshot.phase = "Finished"
	snapshot.round = 6
	snapshot.phaseDeadline = nil
	snapshot.outcome = outcome
	local loserTeam = if outcome == "Victory" then "Enemies" else "Players"
	for _, participant in snapshot.participants do
		participant.hasActed = false
		if participant.team == loserTeam then
			participant.health = 0
			participant.statuses = {}
		end
	end
	return snapshot
end

-- P1's private hand for the planning snapshot. Only ever sent to P1.
function CombatFixtures.privateHand(): PrivateHandSnapshot
	return {
		protocolVersion = VERSION,
		seq = 7,
		battleId = BATTLE_ID,
		participantId = "P1",
		round = 2,
		cards = {
			{ cardId = "c-7f3a", spellId = "ember_cinder_bolt", energyCost = 1, playable = true },
			{ cardId = "c-02bd", spellId = "glacier_crystal_barrier", energyCost = 1, playable = true },
			{ cardId = "c-9e41", spellId = "tempest_static_strike", energyCost = 2, playable = true },
			{ cardId = "c-55c0", spellId = "ember_flame_serpent", energyCost = 3, playable = false },
			{ cardId = "c-d1a8", spellId = "tempest_thunder_drake", energyCost = 4, playable = false },
		},
	}
end

-- What the Resolve phase of round 2 might send, in order.
function CombatFixtures.resolveBatch(): PresentationBatch
	return {
		protocolVersion = VERSION,
		seq = 8,
		battleId = BATTLE_ID,
		round = 2,
		events = {
			{ kind = "PhaseChanged", phase = "Resolve", round = 2, deadline = nil },
			{ kind = "SpellCast", casterId = "P1", spellId = "ember_cinder_bolt", targetId = "E1" },
			{
				kind = "Damage",
				sourceId = "P1",
				targetId = "E1",
				amount = 120,
				absorbed = 0,
				spellId = "ember_cinder_bolt",
			},
			{ kind = "StatusApplied", targetId = "E1", status = "Burn", amount = 40, turns = 3 },
			{ kind = "SpellCast", casterId = "P2", spellId = "glacier_crystal_barrier", targetId = "P2" },
			{ kind = "ShieldGained", targetId = "P2", amount = 150 },
			{ kind = "SpellCast", casterId = "E1", spellId = "tempest_static_strike", targetId = "P1" },
			{
				kind = "Damage",
				sourceId = "E1",
				targetId = "P1",
				amount = 30,
				absorbed = 60,
				spellId = "tempest_static_strike",
			},
			{ kind = "StatusTick", targetId = "E1", status = "Burn", amount = 40 },
			{ kind = "Damage", sourceId = nil, targetId = "E1", amount = 40, absorbed = 0, spellId = nil },
			{ kind = "PhaseChanged", phase = "EndRound", round = 2, deadline = nil },
		},
	}
end

-- Requests a well-behaved client could send during planningSnapshot().
function CombatFixtures.validRequests(): { ClientRequest }
	return {
		{ kind = "Cast", battleId = BATTLE_ID, round = 2, cardId = "c-7f3a", targetId = "E1" },
		{ kind = "Cast", battleId = BATTLE_ID, round = 2, cardId = "c-02bd", targetId = "P1" },
		{ kind = "Pass", battleId = BATTLE_ID, round = 2 },
		{ kind = "Rematch", battleId = BATTLE_ID },
	}
end

return table.freeze(CombatFixtures)
