--!strict
local CombatFixtures = require("../src/shared/CombatFixtures")
local CombatTypes = require("../src/shared/CombatTypes")
local CombatValidation = require("../src/shared/CombatValidation")

return function(T)
	local phases = {}
	for _, phase in CombatTypes.Phases do
		phases[phase] = true
	end

	T.test("valid request fixtures pass validation", function()
		for i, request in CombatFixtures.validRequests() do
			local copy, reason = CombatValidation.validateClientRequest(request)
			T.equal(reason, nil, `request {i} reason`)
			T.truthy(copy, `request {i}`)
		end
	end)

	T.test("snapshots are well formed and public only", function()
		for _, snapshot in
			{
				CombatFixtures.planningSnapshot(),
				CombatFixtures.finishedSnapshot("Victory"),
				CombatFixtures.finishedSnapshot("Defeat"),
			}
		do
			T.equal(snapshot.protocolVersion, CombatTypes.ProtocolVersion, "version")
			T.truthy(phases[snapshot.phase], "phase")
			local ids = {}
			for _, p in snapshot.participants do
				T.truthy(not ids[p.id], `unique id {p.id}`)
				ids[p.id] = true
				T.truthy(p.health >= 0 and p.health <= p.maxHealth, `health of {p.id}`)
				local raw = p :: any
				T.equal(raw.hand, nil, "no hand in public snapshot")
				T.equal(raw.cards, nil, "no cards in public snapshot")
				T.equal(raw.deck, nil, "no deck in public snapshot")
			end
		end
	end)

	T.test("finished snapshots carry an outcome and no deadline", function()
		local finished = CombatFixtures.finishedSnapshot("Defeat")
		T.equal(finished.outcome, "Defeat")
		T.equal(finished.phaseDeadline, nil, "deadline")
		T.equal(CombatFixtures.planningSnapshot().outcome, nil, "planning outcome")
	end)

	T.test("private hand belongs to one participant and matches the snapshot", function()
		local snapshot = CombatFixtures.planningSnapshot()
		local hand = CombatFixtures.privateHand()
		T.equal(hand.battleId, snapshot.battleId, "battle")
		T.equal(hand.round, snapshot.round, "round")
		local owner
		for _, p in snapshot.participants do
			if p.id == hand.participantId then
				owner = p
			end
		end
		T.truthy(owner, "owner exists")
		T.equal(#hand.cards, owner.handCount, "hand count")
		for _, card in hand.cards do
			T.equal(card.playable, card.energyCost <= owner.energy, `playable {card.cardId}`)
		end
	end)

	T.test("resolve batch references known participants and spells", function()
		local ids = {}
		for _, p in CombatFixtures.planningSnapshot().participants do
			ids[p.id] = true
		end
		local spells = {}
		for _, spellId in CombatFixtures.SpellIds do
			spells[spellId] = true
		end
		for i, event in CombatFixtures.resolveBatch().events do
			local e = event :: any
			for _, key in { "casterId", "targetId", "sourceId", "participantId" } do
				if e[key] ~= nil then
					T.truthy(ids[e[key]], `event {i} {key}`)
				end
			end
			if e.spellId ~= nil then
				T.truthy(spells[e.spellId], `event {i} spell`)
			end
		end
	end)

	T.test("fixtures return fresh copies", function()
		local a = CombatFixtures.planningSnapshot()
		a.participants[1].health = 1
		T.equal(CombatFixtures.planningSnapshot().participants[1].health, 420, "unchanged")
	end)
end
