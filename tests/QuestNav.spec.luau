--!strict
-- P10l: the quest navigation arrow's rules (QuestNav), the tracker and the arrow setting.
local ArenaBlueprint = require("../src/shared/Art/ArenaBlueprint")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressState = require("../src/client/UI/ProgressState")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local QuestNav = require("@game/ReplicatedStorage/Shared/Progression/QuestNav")

type Vec = QuestNav.Vec

local function v(x: number, y: number, z: number): Vec
	return { x = x, y = y, z = z }
end

local function stateFor(data: Profile.ProfileData): any
	local s = ProgressState.new()
	ProgressState.applyUpdate(s, { protocolVersion = 1, seq = 1, view = ProgressHub.view(data) }, 0)
	return s
end

return function(T)
	T.test("P10l: every quest objective has a registered anchor in the world", function()
		local anchors = QuestNav.Anchors
		for _, npc in QuestConfig.Npcs do
			T.truthy(anchors.npcs[npc.id], `anchor for {npc.id}`)
		end
		for _, zone in QuestConfig.Zones do
			T.truthy(anchors.zones[zone], `anchor for zone {zone}`)
		end
		for _, quest in QuestConfig.Quests do
			for _, step in quest.steps do
				if step.kind == "Defeat" then
					T.truthy(
						QuestNav.goal({ kind = "Encounter", enemy = step.enemy }, v(0, 0, 0)),
						`a start for {step.enemy}`
					)
				end
			end
		end
		-- The five start points: the Battle Gate (in the arena's frame), the Sentinel Stone, Altar, Spire, Thicket.
		T.equal(#anchors.starts, 5)
		local kinds: { [string]: number } = {}
		for _, start in anchors.starts do
			T.truthy(BattleRules.Encounters[start.encounter], `{start.encounter} is an encounter`)
			kinds[start.encounter] = (kinds[start.encounter] or 0) + 1
		end
		T.equal(kinds.hollow_sentinel, 2, "the Battle Gate and the Sentinel Stone start Hollow Sentinel fights")
		local gate = QuestNav.goal({ kind = "Encounter", enemy = "hollow_sentinel" }, v(0, 0, 40)) :: Vec
		T.truthy(math.abs(gate.z - ArenaBlueprint.Origin.z) < 30, "near the courtyard: the Battle Gate, by the arena")
		local stone = QuestNav.goal({ kind = "Encounter", enemy = "hollow_sentinel" }, v(100, 0, 10)) :: Vec
		T.equal(stone.x, 112, "in the wood: the Sentinel Stone")
	end)

	T.test("P10l: each quest leads to its giver, its current step, then its turn-in", function()
		local first = QuestNav.targetFor({ id = "first_lesson", status = "Available" }) :: any
		T.equal(first.kind, "Npc")
		T.equal(first.id, "professor_sorrel", "a quest to start: its giver")
		local step = QuestNav.targetFor({ id = "first_lesson", status = "Active", step = 1 }) :: any
		T.equal(step.id, "archivist_quill", "TalkTo: that NPC")
		local back = QuestNav.targetFor({ id = "first_lesson", status = "ReadyToTurnIn", step = 2 }) :: any
		T.equal(back.id, "professor_sorrel", "ready: the turn-in NPC")
		local zone = QuestNav.targetFor({ id = "restless_wood", status = "Active", step = 1 }) :: any
		T.equal(zone.kind, "Zone")
		T.equal(zone.id, "hollowmere_wood")
		local fight = QuestNav.targetFor({ id = "echoes_in_the_ruins", status = "Active", step = 1 }) :: any
		T.equal(fight.kind, "Encounter")
		T.equal(fight.enemy, "hollow_sentinel")
		local second = QuestNav.targetFor({ id = "echoes_in_the_ruins", status = "Active", step = 2 }) :: any
		T.equal(second.id, "sunken_ruins", "multi-step quests follow their current step")
		T.equal(QuestNav.targetFor({ id = "first_lesson", status = "Complete" }), nil, "finished: nowhere")
		T.equal(QuestNav.targetFor({ id = "nope", status = "Active" }), nil, "unknown quest: nowhere")
	end)

	T.test("P10l: the followed quest: the player's choice, else hand-ins, quests under way, then new ones", function()
		local entries = QuestNav.entries({
			{ id = "hollow_sentinel", status = "Available" },
			{ id = "restless_wood", status = "Active", step = 1 },
			{ id = "first_lesson", status = "ReadyToTurnIn", step = 2 },
			{ id = "echoes_in_the_ruins", status = "Complete" },
		})
		T.equal(#entries, 3, "finished quests are left out")
		T.equal(entries[1].questId, "first_lesson")
		T.truthy(entries[1].ready, "a hand-in is marked ready")
		T.equal(entries[2].questId, "restless_wood")
		T.equal(entries[3].questId, "hollow_sentinel")
		T.equal((QuestNav.pick(entries, nil) :: any).questId, "first_lesson", "nothing chosen: the first")
		T.equal((QuestNav.pick(entries, "hollow_sentinel") :: any).questId, "hollow_sentinel", "the choice")
		T.equal(
			(QuestNav.pick(entries, "echoes_in_the_ruins") :: any).questId,
			"first_lesson",
			"a finished choice moves on"
		)
		T.equal(QuestNav.nextAfter(entries, "restless_wood"), "hollow_sentinel")
		T.equal(QuestNav.nextAfter(entries, "hollow_sentinel"), "first_lesson", "wraps round")
		T.equal(QuestNav.nextAfter({}, nil), nil)
	end)

	T.test("P10l: reaching, leaving and the softening glow", function()
		local npc: QuestNav.Target = { kind = "Npc", id = "archivist_quill" }
		local quill = QuestNav.goal(npc, v(0, 0, 0)) :: Vec
		T.equal(quill.x, -62)
		T.truthy(QuestNav.reached(npc, v(-56, 0, 0), quill), "within reach")
		T.truthy(not QuestNav.reached(npc, v(-40, 0, 0), quill), "still on the way")
		T.truthy(not QuestNav.rearmed(npc, v(-56, 0, 0), quill), "still there: stays hidden")
		T.truthy(QuestNav.rearmed(npc, v(-40, 0, 0), quill), "walked away: back")
		local live = QuestNav.goal(npc, v(0, 0, 0), v(-50, 3, 4)) :: Vec
		T.equal(live.x, -50, "a moving NPC: the live position")
		local zone: QuestNav.Target = { kind = "Zone", id = "hollowmere_wood" }
		local edge = QuestNav.goal(zone, v(0, 0, 0)) :: Vec
		T.equal(edge.x, 110 - 40, "a zone: the nearest point a little inside its box")
		T.truthy(QuestNav.insideZone("hollowmere_wood", v(edge.x, 5, edge.z)), "that point is inside")
		T.truthy(QuestNav.reached(zone, v(100, 5, 0), edge), "inside the box: reached")
		T.equal(QuestNav.glow(100), 1)
		T.truthy(QuestNav.glow(10) < QuestNav.glow(25), "softer as it gets closer")
		T.equal(QuestNav.glow(0), QuestNav.Rules.GlowNear)
		T.equal(QuestNav.distanceText(41.6), "42 studs")
		T.equal(QuestNav.distanceText(0.4), "Here")
	end)

	T.test("P10l: routes: follow waypoints with a lookahead, re-route sparingly", function()
		local route = { v(0, 0, 0), v(6, 0, 0), v(12, 0, 0), v(12, 0, 12), v(12, 0, 24) }
		local index, aim, left = QuestNav.follow(route, 1, v(0, 0, 0))
		T.equal(index, 2, "the first waypoint is where the player stands: passed")
		T.equal((aim :: Vec).x, 12, "aims at the first waypoint at least Lookahead ahead")
		T.equal(left, 36)
		index, aim, left = QuestNav.follow(route, index, v(11, 0, 1))
		T.equal(index, 4, "reached waypoints are passed (the corner at 12, 0 too)")
		T.equal((aim :: Vec).z, 12)
		T.truthy(left < 26)
		T.truthy(QuestNav.offRoute(route, 1, v(6, 0, 3)) < 3.1, "near the route")
		T.truthy(QuestNav.offRoute(route, 1, v(-20, 0, 20)) > QuestNav.Rules.Deviation, "far off it")

		local target: QuestNav.Target = { kind = "Npc", id = "warden_bramble" }
		local goal = v(12, 0, 24)
		local state: QuestNav.RouteState =
			{ target = target, goal = goal, madeAt = 10, waypoints = route, index = 1, blocked = false }
		T.truthy(not QuestNav.needsRoute(state, target, goal, v(0, 0, 0), 10.5), "not more often than RepathMin")
		T.truthy(not QuestNav.needsRoute(state, target, goal, v(1, 0, 0), 13), "on route, fresh: keep it")
		T.truthy(
			QuestNav.needsRoute(state, { kind = "Npc", id = "archivist_quill" }, goal, v(0, 0, 0), 10.1),
			"a new objective: at once"
		)
		T.truthy(QuestNav.needsRoute(state, target, goal, v(-30, 0, 30), 13), "wandered off")
		T.truthy(QuestNav.needsRoute(state, target, v(40, 0, 24), v(0, 0, 0), 13), "the target moved")
		T.truthy(QuestNav.needsRoute(state, target, goal, v(0, 0, 0), 10 + QuestNav.Rules.RepathMax + 0.1), "too old")
		state.blocked = true
		T.truthy(QuestNav.needsRoute(state, target, goal, v(0, 0, 0), 12), "blocked")
	end)

	T.test("P10l: a new player's first quest shows in the tracker before they talk to anyone", function()
		local data = Profile.new(0)
		T.equal(ProgressState.tracker(stateFor(data)), nil, "no school yet: quests are locked, nothing to follow")
		data.school = "Ember"
		local s = stateFor(data)
		T.equal(ProgressState.tracker(s), "First Lesson: Talk to Professor Sorrel to start")
		local entry = ProgressState.tracked(s) :: QuestNav.Entry
		T.equal((entry.target :: any).id, "professor_sorrel", "the arrow leads to the professor")

		-- Two quests: the tracker counts them, a click moves on, Track picks one, and finishing it moves on.
		data.quests.first_lesson = { step = 2, progress = 0 } :: any
		data.claimed["quest:first_lesson"] = nil
		data.quests.restless_wood = nil
		data.level = 3
		s = stateFor(data)
		local entries = ProgressState.navEntries(s)
		T.equal(entries[1].questId, "first_lesson", "a hand-in first")
		T.truthy(string.find(ProgressState.tracker(s) :: string, "Return to Professor Sorrel", 1, true), "hand-in text")
		if #entries > 1 then
			T.truthy(string.find(ProgressState.tracker(s) :: string, `(1/{#entries})`, 1, true), "counts the quests")
			ProgressState.trackNext(s)
			T.equal((ProgressState.tracked(s) :: any).questId, entries[2].questId, "a click follows the next")
		end
		ProgressState.track(s, "first_lesson")
		T.equal((ProgressState.tracked(s) :: any).questId, "first_lesson")
	end)

	T.test("P10l: the arrow setting saves with progress", function()
		local data = Profile.new(0)
		T.truthy(QuestNav.arrowOn(data.claimed), "on by default")
		T.equal(ProgressHub.view(data).questArrow, true)
		local sent = {}
		local hub = ProgressHub.new({
			net = {
				fire = function(_p, _remote, payload)
					table.insert(sent, payload)
				end,
			},
			getProfile = function()
				return data
			end,
			roll = function()
				return 0.5
			end,
			clock = function()
				return 100
			end,
		} :: any)
		local me = { UserId = 1, DisplayName = "P1" }
		local s = stateFor(data)
		local request = ProgressState.toggleQuestArrow(s)
		T.equal((request :: any).mode, "Off", "on: the toggle turns it off")
		ProgressHub.onRequest(hub, me, request)
		T.equal(data.claimed[QuestNav.OffKey], true, "saved as a claimed key")
		local last = sent[#sent] :: any
		T.equal(last.view.questArrow, false, "the view says off")
		T.truthy(not ProgressState.questArrowOn(stateFor(data)))
		T.truthy(not QuestNav.setArrow(data.claimed, "Maybe"), "only On and Off")
		T.truthy(QuestNav.setArrow(data.claimed, "On"))
		T.equal(data.claimed[QuestNav.OffKey], nil, "On leaves nothing behind")
		T.equal(ProgressTypes.validateRequest({ kind = "SetQuestArrow", mode = "Off", x = 1 }), nil, "no extra fields")
	end)
end
