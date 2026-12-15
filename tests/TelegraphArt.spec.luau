--!strict
-- A batch 7: enemy plans on screen (TelegraphArt): what each plan will do, a marker on every target it will land on,
-- charge wind-ups, the team-up and boss phase callouts and when the HUD shows them, and the looks they play.
local BattleState = require("../src/client/UI/BattleState")
local CombatFixtures = require("@game/ReplicatedStorage/Shared/CombatFixtures")
local EffectPlan = require("../src/shared/Art/EffectPlan")
local ReactionConfig = require("../src/shared/Spells/ReactionConfig")
local SpellConfig = require("../src/shared/Spells/SpellConfig")
local StatusArt = require("../src/shared/Art/StatusArt")
local StatusChips = require("../src/client/UI/StatusChips")
local TelegraphArt = require("../src/shared/Art/TelegraphArt")
local fs = require("@lune/fs")

local NOW = (CombatFixtures.planningSnapshot().phaseDeadline :: number) - 24

-- Two players against the Hollow Sentinel boss (E1) and a second enemy (E2).
local function snapshot(): any
	local s: any = CombatFixtures.planningSnapshot()
	local boss = s.participants[3]
	boss.enemyKind = "hollow_sentinel_boss"
	local thorn = table.clone(boss)
	thorn.id, thorn.slot, thorn.displayName, thorn.enemyKind, thorn.statuses = "E2", 2, "Thorn", nil, {}
	table.insert(s.participants, thorn)
	return s
end

local function find(s: any, id: string): any
	for _, p in s.participants do
		if p.id == id then
			return p
		end
	end
	error(id)
end

local function on(markers: { TelegraphArt.Marker }, targetId: string): { TelegraphArt.Marker }
	local list = {}
	for _, m in markers do
		if m.targetId == targetId then
			table.insert(list, m)
		end
	end
	return list
end

return function(T)
	T.test("A7: every spell's plan reads as one intent, each with an icon", function()
		local by = SpellConfig.ById
		T.equal(TelegraphArt.intentOf(by.enemy_cinder_bolt), "Attack")
		T.equal(TelegraphArt.intentOf(by.enemy_smoldering_thorns), "Attack", "damage and a burn")
		T.equal(TelegraphArt.intentOf(by.enemy_hollow_curse), "Hex", "damage and a curse: the curse is what to watch")
		T.equal(TelegraphArt.intentOf(by.enemy_crystal_barrier), "Ward")
		T.equal(TelegraphArt.intentOf(by.enemy_hollow_slam), "Charge")
		T.equal(TelegraphArt.intentOf(by.enemy_cinder_bolt, true), "Charge", "a charged release")
		local heals = 0
		for _, spell in SpellConfig.All do
			local intent = TelegraphArt.intentOf(spell)
			T.truthy(TelegraphArt.Icons[intent] ~= nil, `{spell.id}: {intent} has an icon`)
			if spell.effects[1] and spell.effects[1].kind == "Heal" and #spell.effects == 1 then
				heals += 1
				T.equal(intent, "Heal", spell.id)
			end
		end
		T.truthy(heals > 0, "some spell only heals")
	end)

	T.test("A7: markers land on every target a plan will hit, numbered per target, only while players plan", function()
		local s = snapshot()
		find(s, "E1").intents = {
			{ spellId = "enemy_cinder_bolt", targetId = "P1" },
			{ spellId = "enemy_crystal_barrier", targetId = "E2" },
		}
		find(s, "E2").intents = { { spellId = "enemy_stormbreak", targetId = "P2", charged = true } }
		find(s, "E2").charging = { spellId = "enemy_stormbreak", targetId = "P2", landsRound = s.round }
		local markers = TelegraphArt.markers(s)
		T.equal(#markers, 4, "Stormbreak on both players, the bolt, the barrier")
		T.equal(markers[1].urgent, true, "a charge landing this round comes first")
		local keys = {}
		for _, m in markers do
			T.truthy(keys[m.key] == nil, `{m.key} is its own`)
			keys[m.key] = true
		end
		local p1 = on(markers, "P1")
		T.equal(#p1, 2)
		T.equal(p1[1].spellId, "enemy_stormbreak")
		T.equal(p1[1].intent, "Charge")
		T.equal(p1[1].rounds, nil, "landing now: no countdown")
		T.equal(p1[1].stack, 1)
		T.equal(p1[2].spellId, "enemy_cinder_bolt")
		T.equal(p1[2].intent, "Attack")
		T.equal(p1[2].school, "Ember")
		T.equal(p1[2].stack, 2)
		T.equal(p1[2].stacks, 2)
		local ward = on(markers, "E2")
		T.equal(#ward, 1)
		T.equal(ward[1].intent, "Ward", "a shield on its own side")
		T.equal(ward[1].casterId, "E1")

		find(s, "P2").health = 0
		T.equal(#on(TelegraphArt.markers(s), "P2"), 0, "nothing on a fallen player")
		find(s, "E2").health = 0
		T.equal(#TelegraphArt.markers(s), 1, "a fallen enemy's plans go with it, and nothing lands on it: the bolt")
		s.phase = "Resolve"
		T.equal(#TelegraphArt.markers(s), 0, "gone once the round plays")
		T.equal(#TelegraphArt.markers(nil), 0)
	end)

	T.test("A7: a charge winding up shows where it is aimed and how many rounds are left", function()
		local s = snapshot()
		find(s, "E1").intents = { { spellId = "enemy_hollow_slam", targetId = "P1" } }
		local fresh = TelegraphArt.markers(s)
		T.equal(#fresh, 1)
		T.equal(fresh[1].intent, "Charge")
		T.equal(fresh[1].urgent, false)
		T.equal(fresh[1].rounds, SpellConfig.ById.enemy_hollow_slam.charge, "cast now: lands that many rounds on")

		-- Mid-charge: no plan names it, but the charge still shows.
		find(s, "E1").intents = {}
		find(s, "E1").charging = { spellId = "enemy_hollow_slam", targetId = "P2", landsRound = s.round + 2 }
		local winding = TelegraphArt.markers(s)
		T.equal(#winding, 1)
		T.equal(winding[1].targetId, "P2")
		T.equal(winding[1].rounds, 2)

		-- The release round: the plan says so, and the charge isn't shown twice.
		find(s, "E1").intents = { { spellId = "enemy_hollow_slam", targetId = "P2", charged = true } }
		find(s, "E1").charging.landsRound = s.round
		local release = TelegraphArt.markers(s)
		T.equal(#release, 1)
		T.equal(release[1].urgent, true)
	end)

	T.test("A7: the enemy row's plan chip carries its intent's icon", function()
		local s = snapshot()
		find(s, "E1").intents = { { spellId = "enemy_hollow_curse", targetId = "P1" } }
		find(s, "E2").charging = { spellId = "enemy_hollow_slam", targetId = "P1", landsRound = s.round + 1 }
		local state = BattleState.new()
		BattleState.applySnapshot(state, s)
		local view = BattleState.view(state, NOW)
		local icons = {}
		for _, row in view.enemies do
			for _, chip in StatusChips.forRow(row) do
				if chip.key == "Intent" then
					icons[row.id] = chip.icon
				end
			end
		end
		T.equal(icons.E1, "IntentHex")
		T.equal(icons.E2, "Charging", "a charge winding up")
		T.truthy(StatusArt.Statuses.Charging ~= nil, "Charging draws like a status (its aura on the enemy)")
	end)

	T.test("A7: team-ups and boss phases call out in their schools' colors, one after another", function()
		for _, reaction in ReactionConfig.All do
			local callout = TelegraphArt.teamUp(reaction.id) :: TelegraphArt.Callout
			T.equal(callout.text, `Team-up! {reaction.displayName}`)
			T.equal(callout.colors[1], reaction.trigger)
			T.equal(callout.colors[2], reaction.setup)
		end
		T.equal(TelegraphArt.teamUp("Nothing"), nil)
		T.equal(TelegraphArt.phaseSchool("hollow_sentinel_boss", 1), "Verdant")
		T.equal(TelegraphArt.phaseSchool("hollow_sentinel_boss", 2), "Tempest")
		T.equal(TelegraphArt.phaseSchool(nil, 1), "Tempest")

		local state = BattleState.new()
		BattleState.applySnapshot(state, snapshot())
		local batch: any = {
			protocolVersion = 1,
			seq = 9,
			battleId = CombatFixtures.BattleId,
			round = 2,
			events = {
				{ kind = "Reaction", reaction = "Overcharge", sourceId = "P1", targetId = "E1" },
				{ kind = "BossPhase", participantId = "E1", phase = 1, name = "The Thicket Wakes" },
			},
		}
		BattleState.applyPresentation(state, batch, NOW)
		T.equal(BattleState.view(state, NOW).callout, nil, "nothing before it lands")
		local late = state.playbackEnd + 0.01
		BattleState.advance(state, late)
		local first = BattleState.view(state, late).callout
		T.truthy(first ~= nil, "the team-up shows as it lands")
		if first then
			T.equal(first.text, "Team-up! Overcharge")
			T.equal(first.style, "TeamUp")
			T.equal(first.colors[1], "Tempest")
			T.equal(first.colors[2], "Ember")
		end
		local next = late + BattleState.CalloutSeconds + 0.01
		local second = BattleState.view(state, next).callout
		T.truthy(second ~= nil, "the boss phase follows")
		if second then
			T.equal(second.text, "The Thicket Wakes")
			T.equal(second.style, "Boss")
			T.equal(second.colors[1], "Verdant", "the Sentinel's first phase is Verdant")
		end
		T.equal(BattleState.view(state, next + BattleState.CalloutSeconds).callout, nil, "then it clears")
	end)

	T.test("P10a: plan markers hide while a round plays, though the planning snapshot is still on screen", function()
		local state = BattleState.new()
		local s = snapshot()
		find(s, "E1").intents = { { spellId = "enemy_cinder_bolt", targetId = "P1" } }
		BattleState.applySnapshot(state, s)
		T.equal(BattleState.isPlaying(state), false, "planning: markers show")
		BattleState.applyPresentation(state, CombatFixtures.resolveBatch(), NOW)
		local next = snapshot()
		next.seq += 10
		next.round += 1
		BattleState.applySnapshot(state, next, NOW)
		T.equal(BattleState.isPlaying(state), true, "the round's events arrived: hide them")
		T.equal((BattleState.shownSnapshot(state, NOW) :: any).phase, "Planning", "though the old snapshot still shows")
		BattleState.advance(state, state.playbackEnd + 0.01)
		T.equal(BattleState.isPlaying(state), false, "played: the next round's plans show")
		T.equal((state.snapshot :: any).round, next.round)
	end)

	T.test("P10a: on screen a charge starts, is released or breaks as its event lands", function()
		local state = BattleState.new()
		local s = snapshot()
		find(s, "E1").charging = { spellId = "enemy_hollow_slam", targetId = "P1", landsRound = s.round }
		BattleState.applySnapshot(state, s)
		local batch: any = {
			protocolVersion = 1,
			seq = 9,
			battleId = CombatFixtures.BattleId,
			round = s.round,
			events = {
				{ kind = "SpellCast", casterId = "E1", spellId = "enemy_hollow_slam", targetId = "P1" },
				{
					kind = "ChargeStarted",
					casterId = "E2",
					spellId = "enemy_hollow_slam",
					targetId = "P2",
					landsRound = s.round + 1,
				},
			},
		}
		BattleState.applyPresentation(state, batch, NOW)
		local before = BattleState.shownSnapshot(state, NOW - 1) :: any
		T.truthy(find(before, "E1").charging ~= nil, "still winding up before the release lands")
		T.equal(find(before, "E2").charging, nil)
		local late = state.playbackEnd - 0.001
		local after = BattleState.shownSnapshot(state, late) :: any
		T.equal(find(after, "E1").charging, nil, "released: its aura goes with the blast, not after the round")
		T.equal(find(after, "E2").charging.landsRound, s.round + 1, "a new charge shows as it starts")
	end)

	T.test("A7: every team-up and boss phase plays its own look", function()
		local looks = fs.readFile("src/client/Presentation/ReactionLooks.luau")
		for _, reaction in ReactionConfig.All do
			local cues = EffectPlan.plan({
				{ kind = "Reaction", reaction = reaction.id, sourceId = "P1", targetId = "E1" } :: any,
			})
			T.equal(cues[1].look, `Reaction{reaction.id}`)
			T.truthy(cues[1].status ~= nil, "the plain look stays as a fallback")
			T.truthy(string.find(looks, `looks.Reaction{reaction.id} = `, 1, true) ~= nil, `{reaction.id} has a look`)
		end
		local cues =
			EffectPlan.plan({ { kind = "BossPhase", participantId = "E1", phase = 2, name = "Hollow Fury" } :: any })
		T.equal(cues[1].look, "BossSurge")
		T.equal(cues[1].phase, 2)
		T.truthy(string.find(looks, "looks.BossSurge = ", 1, true) ~= nil)
		local spells = fs.readFile("src/client/Presentation/SpellLooks.luau")
		T.truthy(string.find(spells, "ReactionLooks, WandLooks }", 1, true) ~= nil, "SpellLooks plays them") -- P17: and the wand
	end)
end
