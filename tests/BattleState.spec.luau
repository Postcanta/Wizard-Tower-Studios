--!strict
-- Client battle state, driven by the contract fixtures. Test ids (H3...) match docs/HUD.md.
local BattleState = require("../src/client/UI/BattleState")
local CombatFixtures = require("@game/ReplicatedStorage/Shared/CombatFixtures")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")

local DEADLINE = CombatFixtures.planningSnapshot().phaseDeadline :: number
local NOW = DEADLINE - 24

local function ready(): BattleState.State
	local state = BattleState.new()
	BattleState.applySnapshot(state, CombatFixtures.planningSnapshot())
	BattleState.applyHand(state, CombatFixtures.privateHand())
	return state
end

local function cardId(spellId: string): string
	for _, card in CombatFixtures.privateHand().cards do
		if card.spellId == spellId then
			return card.cardId
		end
	end
	error(spellId)
end

return function(T)
	T.test("hidden until the first snapshot; then shows party, enemy, hand and timer", function()
		local state = BattleState.new()
		T.equal(BattleState.view(state, NOW).visible, false)
		state = ready()
		local view = BattleState.view(state, NOW)
		T.equal(view.visible, true)
		T.equal(view.roundText, "Round 2")
		T.equal(#view.party, 2)
		T.equal(#view.enemies, 1)
		T.equal(view.party[1].name, "Player One (you)")
		T.equal(view.party[1].shield, 60)
		T.equal(view.enemies[1].burnTurns, 2)
		T.equal(#view.cards, 5)
		T.equal(view.secondsLeft, 24)
		T.equal(view.urgency, "Normal")
		T.equal(view.passEnabled, true)
		T.equal(view.hint, "Pick a card, or Pass")
	end)

	T.test("H7: the timer turns Warning at 10 s and Critical at 5 s, and never goes below 0", function()
		local state = ready()
		T.equal(BattleState.view(state, DEADLINE - 8).urgency, "Warning")
		T.equal(BattleState.view(state, DEADLINE - 3).urgency, "Critical")
		T.equal(BattleState.view(state, DEADLINE + 5).secondsLeft, 0)
	end)

	T.test("H3: unplayable cards explain why; playable cards select and deselect", function()
		local state = ready()
		T.equal(BattleState.tapCard(state, cardId("ember_flame_serpent"), NOW), nil)
		T.equal(BattleState.view(state, NOW).hint, "Needs 3 energy")
		T.equal(state.selectedCardId, nil)
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW + 4)
		local view = BattleState.view(state, NOW + 4)
		T.equal(state.selectedCardId, cardId("ember_cinder_bolt"))
		T.equal(view.hint, "Choose a target for Cinder Bolt", "notice has worn off")
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW + 4)
		T.equal(state.selectedCardId, nil, "second tap deselects")
	end)

	T.test("H4: a damage spell targets only living enemies, and sends one Cast", function()
		local state = ready()
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW)
		local view = BattleState.view(state, NOW)
		T.equal(view.enemies[1].targetable, true)
		T.equal(view.party[2].targetable, false)
		T.equal(BattleState.tapTarget(state, "P2"), nil, "can't hit an ally")
		local request = BattleState.tapTarget(state, "E1") :: any
		T.equal(request.kind, "Cast")
		T.equal(request.cardId, cardId("ember_cinder_bolt"))
		T.equal(request.targetId, "E1")
		T.equal(request.round, 2)
		T.equal(request.participantId, nil, "never says who is acting")
		local after = BattleState.view(state, NOW)
		T.equal(after.cardsLocked, true)
		T.equal(after.passEnabled, false)
		T.equal(BattleState.tapTarget(state, "E1"), nil, "no second action")
	end)

	T.test("H5: a shield targets yourself or an ally, not the enemy", function()
		local state = ready()
		BattleState.tapCard(state, cardId("glacier_crystal_barrier"), NOW)
		local targets = BattleState.validTargets(state)
		T.truthy(targets.P1 and targets.P2, "both players")
		T.equal(targets.E1, nil)
	end)

	T.test("H6: an all-enemy spell casts on a second tap", function()
		local state = ready()
		local hand = CombatFixtures.privateHand()
		for _, card in hand.cards do
			card.playable = true
		end
		hand.seq += 1
		BattleState.applyHand(state, hand)
		local drake = cardId("tempest_thunder_drake")
		T.equal(BattleState.tapCard(state, drake, NOW), nil)
		T.equal(BattleState.view(state, NOW).hint, "Tap Thunder Drake again to cast it at every enemy")
		local request = BattleState.tapCard(state, drake, NOW) :: any
		T.equal(request.kind, "Cast")
		T.equal(request.targetId, "E1")
	end)

	T.test("G27: a team shield casts on a second tap, aimed at your own side", function()
		local state = ready()
		local hand = CombatFixtures.privateHand()
		hand.cards[1].spellId = "glacier_glacial_bastion"
		hand.cards[1].playable = true
		hand.seq += 1
		BattleState.applyHand(state, hand)
		local bastion = hand.cards[1].cardId
		T.equal(BattleState.tapCard(state, bastion, NOW), nil)
		T.equal(BattleState.view(state, NOW).hint, "Tap Glacial Bastion again to cast it on your whole team")
		local targets = BattleState.validTargets(state)
		T.truthy(targets.P1 and targets.P2 and not targets.E1, "allies only")
		local request = BattleState.tapCard(state, bastion, NOW) :: any
		T.equal(request.kind, "Cast")
		T.truthy(request.targetId == "P1" or request.targetId == "P2", "an ally names the group")
	end)

	T.test("U22: a refused card shakes for a moment, and so does one you can't afford", function()
		local state = ready()
		local hand = CombatFixtures.privateHand()
		for _, card in hand.cards do
			card.playable = true
		end
		hand.seq += 1
		BattleState.applyHand(state, hand)
		local bolt = cardId("ember_cinder_bolt")
		BattleState.tapCard(state, bolt, NOW)
		T.truthy(BattleState.tapTarget(state, "E1"), "cast sent")
		BattleState.applyRejection(
			state,
			{ protocolVersion = 1, battleId = CombatFixtures.BattleId, reason = "WrongRound" },
			NOW
		)
		local function shaking(at: number): { [string]: boolean }
			local result = {}
			for _, card in BattleState.view(state, at).cards do
				result[card.cardId] = card.shaking
			end
			return result
		end
		T.equal(shaking(NOW)[bolt], true, "the refused card shakes")
		T.equal(shaking(NOW + BattleState.ShakeSeconds + 0.1)[bolt], false, "then stops")

		local poor = ready() -- the fixture hand has unplayable cards
		for _, card in CombatFixtures.privateHand().cards do
			if not card.playable then
				BattleState.tapCard(poor, card.cardId, NOW)
				local shook = false
				for _, c in BattleState.view(poor, NOW).cards do
					if c.cardId == card.cardId then
						shook = c.shaking
					end
				end
				T.truthy(shook, "unaffordable card shakes")
				break
			end
		end
	end)

	T.test("H8: Pass sends once, then waits", function()
		local state = ready()
		local request = BattleState.pass(state) :: any
		T.equal(request.kind, "Pass")
		T.equal(BattleState.pass(state), nil)
		T.equal(BattleState.view(state, NOW).hint, "Waiting for the round to resolve...", "P2 already acted")
	end)

	T.test("H9: a refusal unlocks the hand and says why, for a few seconds", function()
		local state = ready()
		BattleState.pass(state)
		BattleState.applyRejection(
			state,
			{ protocolVersion = 1, battleId = CombatFixtures.BattleId, reason = "WrongRound" },
			NOW
		)
		local view = BattleState.view(state, NOW)
		T.equal(view.hint, "Too late: the round moved on")
		T.equal(view.passEnabled, true)
		T.equal(BattleState.view(state, NOW + BattleState.NoticeSeconds).hint, "Pick a card, or Pass")
	end)

	T.test("H10: who is still choosing is shown by name; old snapshots are ignored", function()
		local state = ready()
		local waiting = CombatFixtures.planningSnapshot()
		waiting.seq += 1
		waiting.participants[2].hasActed = false
		BattleState.applySnapshot(state, waiting)
		BattleState.pass(state)
		T.equal(BattleState.view(state, NOW).hint, "Waiting for Player Two...")
		local stale = CombatFixtures.planningSnapshot()
		stale.seq = 1
		stale.round = 1
		BattleState.applySnapshot(state, stale)
		T.equal((state.snapshot :: any).round, 2, "stale snapshot ignored")
	end)

	T.test("a new round clears the selection and the waiting state", function()
		local state = ready()
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW)
		BattleState.tapTarget(state, "E1")
		local nextRound = CombatFixtures.planningSnapshot()
		nextRound.seq += 5
		nextRound.round = 3
		BattleState.applySnapshot(state, nextRound)
		T.equal(state.submitted, false)
		T.equal(state.selectedCardId, nil)
		T.equal(BattleState.view(state, NOW).passEnabled, true)
	end)

	T.test("the battle log reads the resolve events in plain words, newest last", function()
		local state = ready()
		BattleState.applyPresentation(state, CombatFixtures.resolveBatch())
		local log = BattleState.view(state, NOW).log
		T.equal(#log, BattleState.LogLines, "only the last few lines")
		T.equal(log[#log], "Hollow Sentinel took 40 damage from burning")
		T.truthy(string.find(table.concat(log, "\n"), "You took 30 damage (60 blocked)", 1, true), "you, with shield")
	end)

	T.test("H12: result banner, rematch and leave", function()
		local state = ready()
		BattleState.applySnapshot(state, CombatFixtures.finishedSnapshot("Victory"))
		local view = BattleState.view(state, NOW)
		T.truthy(view.banner, "banner shown")
		T.equal((view.banner :: any).outcome, "Victory")
		T.equal(view.passEnabled, false)
		local request = BattleState.rematch(state) :: any
		T.equal(request.kind, "Rematch")
		T.equal(BattleState.rematch(state), nil, "only once")
		T.equal((BattleState.view(state, NOW).banner :: any).rematchText, "Waiting for the others...")
		T.equal((BattleState.view(state, NOW).banner :: any).leaveEnabled, true, "can still leave while waiting")
		local leave = BattleState.leave(state) :: any
		T.equal(leave.kind, "Leave")
		T.equal(BattleState.leave(state), nil, "leave sent once")
		local banner = BattleState.view(state, NOW).banner :: any
		T.equal(banner.leaveEnabled, false, "leave greys out")
		T.equal(banner.rematchEnabled, false, "and so does rematch")
		local closing = CombatFixtures.finishedSnapshot("Victory")
		closing.seq += 5
		closing.phase = "Cleanup"
		BattleState.applySnapshot(state, closing)
		T.truthy(state.closed, "the server's closing snapshot hides the HUD")
	end)

	T.test("defeated players can't act and are told the team fights on", function()
		local state = ready()
		local snapshot = CombatFixtures.planningSnapshot()
		snapshot.seq += 1
		snapshot.participants[1].health = 0
		BattleState.applySnapshot(state, snapshot)
		T.equal(BattleState.pass(state), nil)
		T.equal(BattleState.view(state, NOW).hint, "You were defeated. Your team fights on.")
		T.equal(BattleState.view(state, NOW).party[1].defeated, true)
	end)

	T.test("cleanup hides the HUD; a new battle starts fresh", function()
		local state = ready()
		BattleState.applyPresentation(state, CombatFixtures.resolveBatch())
		local cleanup = CombatFixtures.finishedSnapshot("Defeat")
		cleanup.seq += 10
		cleanup.phase = "Cleanup"
		BattleState.applySnapshot(state, cleanup)
		T.equal(BattleState.view(state, NOW).visible, false)
		local other = CombatFixtures.planningSnapshot()
		other.battleId = "another-battle"
		other.seq = 1
		BattleState.applySnapshot(state, other)
		T.equal(BattleState.view(state, NOW).visible, true)
		T.equal(#state.log, 0, "old log cleared")
		T.equal(state.hand, nil, "old hand dropped")
	end)

	T.test(
		"G29: heals, freezes, charms and weaknesses read plainly; rows show them and an enemy's weak schools",
		function()
			local state = ready()
			local lines = {}
			for _, event in
				{
					{ kind = "Healed", sourceId = "P1", targetId = "P1", amount = 180 },
					{ kind = "StatusApplied", targetId = "E1", status = "Freeze", amount = 0, turns = 1 },
					{ kind = "StatusApplied", targetId = "E1", status = "Freeze", amount = 0, turns = 0 },
					{ kind = "StatusTick", targetId = "E1", status = "Freeze", amount = 0 },
					{ kind = "StatusApplied", targetId = "P1", status = "Charm", amount = 40 },
					{ kind = "StatusApplied", targetId = "E1", status = "Weakness", amount = 40 },
					{ kind = "StatusApplied", targetId = "E1", status = "Mark", amount = 50 }, -- G36
					{ kind = "StatusTick", targetId = "E1", status = "Mark", amount = 50 },
					{ kind = "StatusApplied", targetId = "P1", status = "Taunt", amount = 0, turns = 2 }, -- G37
					{ kind = "StatusApplied", targetId = "P1", status = "Reflect", amount = 120 }, -- G38
					{ kind = "StatusTick", targetId = "P1", status = "Reflect", amount = 35 },
					{ kind = "Damage", sourceId = "P1", targetId = "E1", amount = 35, absorbed = 0 },
					{ kind = "EnergyGained", targetId = "P1", amount = 3 }, -- G39
					{ kind = "EnergyGained", targetId = "P1", amount = 0 },
					{ kind = "Reaction", reaction = "ThermalShatter", sourceId = "P1", targetId = "E1" }, -- G40
					{
						kind = "Damage",
						sourceId = "P1",
						targetId = "E1",
						amount = 212,
						absorbed = 0,
						reaction = "ThermalShatter",
					},
					{ kind = "StatusApplied", targetId = "P1", status = "Regen", amount = 60, turns = 3 }, -- G41
					{ kind = "StatusApplied", targetId = "E1", status = "Interrupt", amount = 0, turns = 1 }, -- G43
					{ kind = "StatusApplied", targetId = "E1", status = "Interrupt", amount = 0, turns = 0 },
					{ kind = "StatusTick", targetId = "E1", status = "Interrupt", amount = 0 },
					{ kind = "Revived", sourceId = "P1", targetId = "P1", health = 210 }, -- G44
				} :: { any }
			do
				table.insert(lines, BattleState.describe(state, event) :: string)
			end
			T.equal(lines[1], "You healed 180")
			T.equal(lines[2], "Hollow Sentinel is frozen and will lose its next turn")
			T.equal(lines[3], "Hollow Sentinel shrugs off the frost")
			T.equal(lines[4], "Hollow Sentinel is frozen and loses the turn")
			T.equal(lines[5], "Your next spell deals 40% more")
			T.equal(lines[6], "Hollow Sentinel's next spell deals 40% less")
			T.equal(lines[7], "Hollow Sentinel is marked: the next spell to hit it deals 50% more")
			T.equal(lines[8], "Hollow Sentinel's mark went off (+50%)")
			T.equal(lines[9], "You draw the enemies' attacks")
			T.equal(lines[10], "You are warded by mirror ice (reflects up to 120)")
			T.equal(lines[11], "Your mirror ice sends 35 back")
			T.equal(lines[12], "Hollow Sentinel took 35 damage (reflected)")
			T.equal(lines[13], "You gained 3 energy")
			T.equal(lines[14], "Your energy is already full")
			T.equal(lines[15], "Thermal Shatter! Frost shatters Hollow Sentinel's flames")
			T.equal(lines[16], "Hollow Sentinel took 212 damage (Thermal Shatter)")
			T.equal(lines[17], "You glow warmly: 60 healing a round for 3 rounds")
			T.equal(lines[18], "Hollow Sentinel is stunned: its next spell this round fizzles")
			T.equal(lines[19], "Hollow Sentinel shrugs off the stun")
			T.equal(lines[20], "Hollow Sentinel's spell fizzles")
			T.equal(lines[21], "You rise from the ashes with 210 health")

			local snapshot = CombatFixtures.planningSnapshot() :: any
			snapshot.seq += 1
			for _, p in snapshot.participants do
				if p.id == "E1" then
					table.insert(p.statuses, { kind = "Freeze", amount = 0, turnsLeft = 1 })
					table.insert(p.statuses, { kind = "Weakness", amount = 40 })
					table.insert(p.statuses, { kind = "Mark", amount = 50 })
				end
			end
			BattleState.applySnapshot(state, snapshot)
			local enemy = BattleState.view(state, NOW).enemies[1]
			T.truthy(enemy.frozen, "frozen")
			T.equal(enemy.weakness, 40)
			T.equal(enemy.mark, 50, "G36")
			T.equal(enemy.weakTo, "Glacier, Tempest", "the Sentinel's weak schools")
			T.equal(BattleState.view(state, NOW).party[1].weakTo, nil, "players have none")
			T.equal(BattleState.view(state, NOW).party[1].taunting, false, "G37: not taunting")
		end
	)

	T.test("U23: health, shields and the log change when each effect lands, not when the round arrives", function()
		local state = ready()
		local batch = CombatFixtures.resolveBatch()
		local _, finish, landsAt = EffectPlan.plan(batch.events)
		local hitE1, hitP1 = landsAt[3], landsAt[8] -- Cinder Bolt hits the Sentinel; Static Strike hits you
		local function row(view: any, id: string)
			for _, r in view.party do
				if r.id == id then
					return r
				end
			end
			for _, r in view.enemies do
				if r.id == id then
					return r
				end
			end
			return nil
		end
		local before = row(BattleState.view(state, NOW), "E1").health
		local burnBefore = row(BattleState.view(state, NOW), "E1").burnTurns

		T.equal(BattleState.applyPresentation(state, batch, NOW), 0, "the first batch plays at once")
		-- The server's next state arrives right behind the events...
		local after = CombatFixtures.planningSnapshot()
		after.seq += 10
		after.round = 3
		after.participants[3].health = before - 160
		BattleState.applySnapshot(state, after, NOW)
		-- ...but waits until the round has been shown.
		T.equal((state.snapshot :: any).round, 2, "new round held back")
		local view = BattleState.view(state, NOW)
		T.equal(row(view, "E1").health, before, "nothing hit yet")
		T.equal(#view.log, 0, "no log lines yet")
		T.equal(view.cardsLocked, true, "no casting while the round plays")

		BattleState.advance(state, NOW + hitE1 - 0.01)
		T.equal(row(BattleState.view(state, NOW + hitE1 - 0.01), "E1").health, before, "just before the bolt hits")
		BattleState.advance(state, NOW + hitE1)
		view = BattleState.view(state, NOW + hitE1)
		T.equal(row(view, "E1").health, before - 120, "the bolt's damage shows as it hits")
		T.equal(row(view, "E1").burnTurns, burnBefore, "the new burn hasn't landed yet")
		T.equal(view.log[#view.log], "Hollow Sentinel took 120 damage", "its log line appears with it")

		local p1 = row(BattleState.view(state, NOW + hitP1 - 0.01), "P1")
		view = BattleState.view(state, NOW + hitP1)
		T.equal(row(view, "P1").health, p1.health - 30, "your health drops when the strike lands")
		T.equal(row(view, "P2").shield, 150, "Player Two's barrier is up")
		T.equal(row(view, "E1").burnTurns, 3, "the Sentinel is burning")
		local shown = BattleState.shownSnapshot(state, NOW + hitP1) :: any
		T.equal(shown.participants[3].health, before - 120, "the arena sees the same")

		-- A second batch (the next round's start) plays after this one.
		local start =
			{ protocolVersion = batch.protocolVersion, seq = 9, battleId = batch.battleId, round = 3, events = {} }
		local wait = BattleState.applyPresentation(state, start :: any, NOW + 1)
		T.truthy(math.abs(wait - (finish - 1)) < 0.001, "queued behind the first")

		T.equal(BattleState.advance(state, NOW + finish - 0.01), false)
		T.equal(BattleState.advance(state, NOW + finish), true, "the held snapshot applies once it's all shown")
		T.equal((state.snapshot :: any).round, 3)
		T.equal(row(BattleState.view(state, NOW + finish), "E1").health, before - 160, "the server's numbers")
		T.equal(BattleState.view(state, NOW + finish).cardsLocked, false, "next round: cards unlock")
	end)

	T.test("U23: closing the battle doesn't wait for effects", function()
		local state = ready()
		BattleState.applyPresentation(state, CombatFixtures.resolveBatch(), NOW)
		local cleanup = CombatFixtures.planningSnapshot()
		cleanup.seq += 10
		cleanup.phase = "Cleanup"
		BattleState.applySnapshot(state, cleanup, NOW)
		T.equal(state.closed, true)
		T.equal(#state.playing, 0, "playback dropped")
	end)

	T.test("P7: every reaction in the registry has a log line, a damage tag and a look", function()
		local ReactionConfig = require("@game/ReplicatedStorage/Shared/Spells/ReactionConfig")
		local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")
		local state = ready()
		for _, reaction in ReactionConfig.All do
			T.truthy(SchoolConfig.ById[reaction.trigger] and SchoolConfig.ById[reaction.setup], `{reaction.id} schools`)
			T.truthy(reaction.trigger ~= reaction.setup, `{reaction.id} needs two schools`)
			T.truthy(reaction.percent > 0, `{reaction.id} percent`)
			local line = BattleState.describe(
				state,
				{ kind = "Reaction", reaction = reaction.id, sourceId = "P1", targetId = "E1" } :: any
			)
			T.truthy(line and string.find(line, reaction.displayName, 1, true), `{reaction.id} line`)
			local tag = BattleState.describe(
				state,
				{ kind = "Damage", sourceId = "P1", targetId = "E1", amount = 5, absorbed = 0, reaction = reaction.id } :: any
			)
			T.truthy(tag and string.find(tag, `({reaction.displayName})`, 1, true), `{reaction.id} damage tag`)
			T.truthy(EffectPlan.ReactionLooks[reaction.id], `{reaction.id} look`)
		end
	end)

	T.test("P9: a cleanse reads in the log", function()
		local state = ready()
		local line = BattleState.describe(
			state,
			{ kind = "Cleansed", sourceId = "P1", targetId = "E1", burns = 1, weakness = 30, freeze = false } :: any
		)
		T.truthy(line and string.find(line, "cleansed", 1, true), "cleansed")
		local none = BattleState.describe(
			state,
			{ kind = "Cleansed", sourceId = "P1", targetId = "E1", burns = 0, weakness = 0, freeze = false } :: any
		)
		T.truthy(none and string.find(none, "nothing to cleanse", 1, true), "nothing")
	end)

	T.test("P9: an enemy row telegraphs its plan, and a charge landing this round comes first", function()
		local state = BattleState.new()
		local snapshot = CombatFixtures.planningSnapshot() :: any
		snapshot.participants[3].intents = {
			{ spellId = "enemy_frost_lance", targetId = "P2" },
			{ spellId = "enemy_hollow_slam", targetId = "P1", charged = true },
		}
		BattleState.applySnapshot(state, snapshot)
		BattleState.applyHand(state, CombatFixtures.privateHand())
		local row = BattleState.view(state, NOW).enemies[1]
		T.equal(row.intent, "Next: Hollow Slam lands on you this round!, Frost Lance at Player Two")
		T.equal(row.intentDanger, true)
		-- After planning: only a charge still winding up shows.
		local later = CombatFixtures.planningSnapshot() :: any
		later.seq += 1
		later.participants[3].charging = { spellId = "enemy_hollow_slam", targetId = "P1", landsRound = 3 }
		BattleState.applySnapshot(state, later)
		row = BattleState.view(state, NOW).enemies[1]
		T.equal(row.intent, "Charging Hollow Slam at you")
		T.equal(row.intentDanger, false)
		local line = BattleState.describe(
			state,
			{ kind = "ChargeBroken", casterId = "E1", spellId = "enemy_hollow_slam", reason = "Interrupt" } :: any
		)
		T.equal(line, "Hollow Sentinel's Hollow Slam is broken (interrupted)")
	end)

	T.test(
		"P14: an enemy interrupt is telegraphed first, as a danger, and a stun on you reads in your words",
		function()
			local state = BattleState.new()
			local snapshot = CombatFixtures.planningSnapshot() :: any
			snapshot.participants[3].intents = {
				{ spellId = "enemy_frost_lance", targetId = "P2" },
				{ spellId = "enemy_static_snap", targetId = "P1" },
			}
			BattleState.applySnapshot(state, snapshot)
			BattleState.applyHand(state, CombatFixtures.privateHand())
			local row = BattleState.view(state, NOW).enemies[1]
			T.equal(row.intent, "Next: Static Snap at you: fizzles their spell! (fast), Frost Lance at Player Two")
			T.equal(row.intentDanger, true)
			local stunned = BattleState.describe(
				state,
				{ kind = "StatusApplied", targetId = "P1", status = "Interrupt", amount = 0, turns = 1 } :: any
			)
			T.equal(stunned, "You are stunned: your spell this round fizzles")
			local blocked = BattleState.describe(
				state,
				{ kind = "StatusApplied", targetId = "P1", status = "Interrupt", amount = 0, turns = 0 } :: any
			)
			T.equal(blocked, "You shrug off the stun")
		end
	)

	T.test("P17: the wand: shown only when the battle has it; picked like a card, cast at a target", function()
		local plain = ready()
		T.equal(BattleState.view(plain, NOW).wand, nil)
		BattleState.tapWand(plain)
		T.equal(plain.selectedCardId, nil, "no wand without the flag")
		local state = BattleState.new()
		local snapshot = CombatFixtures.planningSnapshot() :: any
		BattleState.applySnapshot(state, snapshot)
		local withWand = CombatFixtures.privateHand() :: any
		withWand.wand = "wand_spark"
		BattleState.applyHand(state, withWand)
		local view = BattleState.view(state, NOW)
		T.equal((view.wand :: any).enabled, true)
		T.equal((view.wand :: any).selected, false)
		BattleState.tapWand(state)
		view = BattleState.view(state, NOW)
		T.equal((view.wand :: any).selected, true)
		T.equal(view.hint, "Choose a target for Wand Spark")
		T.truthy(BattleState.validTargets(state)["E1"], "enemies are targets")
		BattleState.applyHand(state, withWand)
		T.equal(state.selectedCardId, "wand", "a new hand keeps it picked")
		local request = BattleState.tapTarget(state, "E1") :: any
		T.equal(request.cardId, "wand")
		T.equal(request.targetId, "E1")
	end)

	T.test("P15: finite decks: the deck counter and list, warnings, Discard, and why a fight was lost", function()
		local function finite(deckLeft: number): BattleState.State
			local state = BattleState.new()
			local snapshot = CombatFixtures.planningSnapshot() :: any
			snapshot.finiteDeck = true
			BattleState.applySnapshot(state, snapshot)
			local hand = CombatFixtures.privateHand() :: any
			hand.pile = {
				{ spellId = "ember_cinder_bolt", deck = deckLeft, hand = 1, used = 2 },
				{ spellId = "glacier_crystal_barrier", deck = 0, hand = 1, used = 1 },
			}
			BattleState.applyHand(state, hand)
			return state
		end
		-- Off: nothing new shows.
		local plain = ready()
		local off = BattleState.view(plain, NOW)
		T.equal(off.deck, nil)
		T.equal(off.discardEnabled, false)
		BattleState.tapCard(plain, cardId("ember_cinder_bolt"), NOW)
		T.equal(BattleState.discard(plain), nil, "no discards without finite decks")

		local state = finite(5)
		local view = BattleState.view(state, NOW)
		T.equal((view.deck :: any).text, "Deck 5/10 · Used 3")
		T.equal((view.deck :: any).warning, "None")
		T.equal(view.discardEnabled, false, "nothing picked")
		BattleState.toggleDeck(state)
		view = BattleState.view(state, NOW)
		T.equal((view.inspect :: any).title, "Your deck")
		T.equal((view.inspect :: any).lines[1], "Cinder Bolt: 5 of 8 left to draw, 1 in hand")
		T.equal(view.inspectHeld, true, "shown on phones too")
		-- Pick a card: Discard is offered, and sends the card (it isn't the action).
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW)
		view = BattleState.view(state, NOW)
		T.equal(view.discardEnabled, true)
		T.truthy(string.find(view.hint, "(or Discard it)", 1, true))
		local request = BattleState.discard(state) :: any
		T.equal(request.kind, "Discard")
		T.equal(request.cardId, cardId("ember_cinder_bolt"))
		T.equal(state.submitted, false, "still free to act")
		-- Warnings.
		T.equal((BattleState.view(finite(2), NOW).deck :: any).warning, "Low")
		T.truthy(string.find(BattleState.view(finite(2), NOW).hint, "Only 2 cards left to draw", 1, true))
		local empty = BattleState.view(finite(0), NOW)
		T.equal((empty.deck :: any).warning, "Empty")
		T.equal(empty.hint, "Your deck is empty: these are your last cards.")
		local out = finite(0)
		local snapshot = CombatFixtures.planningSnapshot() :: any
		snapshot.finiteDeck = true
		snapshot.participants[1].exhausted = true
		snapshot.participants[1].hasActed = true
		snapshot.seq += 1
		BattleState.applySnapshot(out, snapshot)
		T.equal(BattleState.view(out, NOW).hint, "You're out of spells: you pass each round.")
		-- Lost for want of spells.
		T.equal(
			BattleState.describe(out, { kind = "BattleEnded", outcome = "Defeat", reason = "OutOfSpells" } :: any),
			"Defeat: out of spells"
		)
	end)

	T.test(
		"G42: an initiative battle labels cards, marks fast enemy plans, and shows and logs the turn order",
		function()
			local function cardText(state: BattleState.State, spellId: string): string
				for _, card in BattleState.view(state, NOW).cards do
					if card.cardId == cardId(spellId) then
						return card.description
					end
				end
				error(spellId)
			end
			local legacy = ready()
			T.equal(
				string.find(cardText(legacy, "glacier_crystal_barrier"), "Fast.", 1, true),
				nil,
				"no labels in legacy order"
			)
			local state = BattleState.new()
			local snapshot = CombatFixtures.planningSnapshot() :: any
			snapshot.initiative = true
			snapshot.participants[3].intents = { { spellId = "enemy_frost_lance", targetId = "P2", speed = 2 } }
			snapshot.participants[1].hasActed = true
			snapshot.turnOrder = { { participantId = "E1", speed = 2 }, { participantId = "P1", speed = 1 } }
			BattleState.applySnapshot(state, snapshot)
			BattleState.applyHand(state, CombatFixtures.privateHand())
			T.equal(string.sub(cardText(state, "glacier_crystal_barrier"), 1, 5), "Fast.", "a shield is fast")
			T.equal(string.sub(cardText(state, "tempest_thunder_drake"), 1, 5), "Slow.", "a heavy summon is slow")
			T.equal(
				string.find(cardText(state, "ember_cinder_bolt"), "Fast.", 1, true),
				nil,
				"an ordinary spell has no label"
			)
			T.equal(BattleState.view(state, NOW).enemies[1].intent, "Next: Frost Lance at Player Two (fast)")
			local view = BattleState.view(state, NOW)
			T.truthy(string.find(view.hint, "Order: Hollow Sentinel » You", 1, true), "projected order in the hint")
			local line = BattleState.describe(
				state,
				{
					kind = "TurnOrder",
					slots = { { participantId = "P1", speed = 2 }, { participantId = "E1", speed = 0 } },
				} :: any
			)
			T.equal(line, "Turn order: You » Hollow Sentinel")
		end
	)

	T.test("P8a2: hovering or picking a card grows it; a tap drops a stale hover", function()
		local state = ready()
		local function zoomed(): any
			local found = nil
			for _, card in BattleState.view(state, NOW).cards do
				T.truthy(card.face, `{card.name} has its card words`)
				if card.zoomed then
					T.truthy(found == nil, "one card at most")
					found = card
				end
			end
			return found
		end
		T.equal(zoomed(), nil, "nothing picked")
		BattleState.hoverCard(state, cardId("ember_flame_serpent"))
		local card = zoomed()
		T.truthy(card and card.name == "Flame Serpent", "hovered (even when it can't be afforded)")
		BattleState.hoverCard(state, nil)
		T.equal(zoomed(), nil)
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW)
		T.equal(zoomed().name, "Cinder Bolt", "picked")
		BattleState.hoverCard(state, cardId("ember_flame_serpent"))
		T.equal(zoomed().name, "Flame Serpent", "hover wins")
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW) -- deselects, and drops the hover
		T.equal(zoomed(), nil)
		BattleState.tapCard(state, cardId("ember_cinder_bolt"), NOW)
		BattleState.hoverCard(state, "gone")
		T.equal(zoomed().name, "Cinder Bolt", "a hover on a card no longer in the hand doesn't count")
		state.submitted = true -- P10l: the spell is in: the hand sinks and nothing stays enlarged
		T.equal(zoomed(), nil, "locked in: no enlarged card")
		state.submitted = false
		T.equal(BattleState.view(state, NOW).inspect, nil, "cards no longer use the details panel")
	end)

	T.test("P8c: the full log keeps every line; the toggle shows it", function()
		local state = ready()
		BattleState.applyPresentation(state, CombatFixtures.resolveBatch())
		T.equal(#state.log, BattleState.LogLines, "the short log stays short")
		T.truthy(#state.history > BattleState.LogLines, `full log has {#state.history}`)
		local view = BattleState.view(state, NOW)
		T.equal(view.logOpen, false)
		T.equal(#view.history, 0, "not sent while closed")
		BattleState.toggleLog(state)
		view = BattleState.view(state, NOW)
		T.equal(view.logOpen, true)
		T.equal(#view.history, #state.history)
		T.equal(view.history[#view.history], state.log[#state.log], "ends with the newest line")
		BattleState.toggleLog(state)
		T.equal(BattleState.view(state, NOW).logOpen, false)
	end)

	T.test("P8c: the banner sums up the battle per player, you first", function()
		local state = ready()
		BattleState.applyPresentation(state, CombatFixtures.resolveBatch())
		local t1, t2 = state.tallies.P1, state.tallies.P2
		T.equal(t1.damage, 120, "spell damage to the enemy (not the burn tick)")
		T.equal(t1.spells, 1)
		T.equal(t1.biggestHit, 120)
		T.equal(t2.shielding, 150, "the shield goes to whoever cast the spell")
		T.equal(state.tallies.E1, nil, "players only")
		BattleState.applySnapshot(state, CombatFixtures.finishedSnapshot("Victory"))
		local banner = BattleState.view(state, NOW).banner :: any
		T.equal(banner.summary[1], "Won in 6 rounds")
		T.equal(banner.summary[2], "You: 120 damage · 1 spell")
		T.equal(banner.summary[3], "Player Two: 0 damage · 150 shielded · 1 spell")
		local lost = BattleState.new()
		BattleState.applySnapshot(lost, CombatFixtures.finishedSnapshot("Defeat"))
		T.equal(BattleState.summary(lost)[1], "Lost after 6 rounds")
	end)

	T.test("P8c: a rematch starts the numbers again and marks the log; a new battle clears it", function()
		local state = ready()
		BattleState.applyPresentation(state, CombatFixtures.resolveBatch())
		BattleState.applySnapshot(state, CombatFixtures.finishedSnapshot("Victory"))
		local lines = #state.history
		local again = CombatFixtures.planningSnapshot()
		again.seq, again.round = 30, 1
		BattleState.applySnapshot(state, again)
		T.equal(next(state.tallies), nil, "numbers reset")
		T.equal(#state.history, lines + 1)
		T.equal(state.history[#state.history], "— Rematch —")
		local other = CombatFixtures.planningSnapshot()
		other.battleId = "another"
		BattleState.applySnapshot(state, other)
		T.equal(#state.history, 0, "a new battle starts a new log")
		T.equal(state.logOpen, false)
	end)
end
