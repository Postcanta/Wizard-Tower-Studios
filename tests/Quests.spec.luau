--!strict
local ItemConfig = require("@game/ReplicatedStorage/Shared/Progression/ItemConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")

local function student(): Profile.ProfileData
	local data = Profile.new(0)
	Profile.chooseSchool(data, "Ember")
	return data
end

return function(T)
	T.test("quest content: people, places, enemies, items and prerequisites all exist", function()
		local seen = {}
		for _, quest in QuestConfig.Quests do
			T.truthy(QuestConfig.npc(quest.giver), `{quest.id} giver`)
			T.truthy(QuestConfig.npc(quest.turnIn), `{quest.id} turn-in`)
			T.truthy(quest.level >= 1 and quest.level <= ProgressionConfig.MaxLevel, `{quest.id} level`)
			T.truthy(#quest.steps >= 1, `{quest.id} has steps`)
			for _, step in quest.steps do
				local s = step :: any
				if s.kind == "TalkTo" then
					T.truthy(QuestConfig.npc(s.npc), `{quest.id} talks to a real NPC`)
				elseif s.kind == "Visit" then
					T.truthy(table.find(QuestConfig.Zones, s.zone), `{quest.id} zone {s.zone}`)
				else
					T.truthy(ProgressionConfig.BattleRewards[s.enemy], `{quest.id} enemy {s.enemy}`)
					T.truthy(s.count >= 1, `{quest.id} count`)
				end
			end
			for itemId in quest.reward.items or {} do
				T.truthy(ItemConfig.get(itemId), `{quest.id} reward {itemId}`)
			end
			for _, required in quest.requires do
				T.truthy(seen[required], `{quest.id} requires {required}, listed earlier`)
			end
			for _, key in { "offer", "active", "complete" } do
				T.truthy(#(quest.dialogue :: any)[key] >= 1, `{quest.id} {key} lines`)
			end
			seen[quest.id] = true
		end
		for _, npc in QuestConfig.Npcs do
			T.truthy(table.find(QuestConfig.Zones, npc.zone), `{npc.id} zone`)
		end
		for _, rewards in ProgressionConfig.BattleRewards do
			for _, drop in rewards.drops do
				T.truthy(ItemConfig.get(drop.item), `drop {drop.item}`)
			end
		end
	end)

	T.test("the whole quest line can be played start to finish", function()
		local data = student()
		T.equal(Quests.status(data, "first_lesson"), "Available", "first quest open")
		T.equal(Quests.status(data, "restless_wood"), "Locked", "second locked")
		T.equal(#Quests.forNpc(data, "professor_sorrel"), 1, "professor offers")

		T.truthy(Quests.accept(data, "first_lesson"), "accept 1")
		T.equal(Quests.forNpc(data, "professor_sorrel")[1].action, "Active", "professor tracks it")
		T.equal(#Quests.onEvent(data, { kind = "TalkTo", npc = "warden_bramble" }), 0, "wrong NPC")
		T.equal(Quests.onEvent(data, { kind = "TalkTo", npc = "archivist_quill" })[1], "first_lesson", "progress")
		T.equal(Quests.status(data, "first_lesson"), "ReadyToTurnIn", "ready")
		T.equal((Quests.turnIn(data, "first_lesson", "archivist_quill")), nil, "only at the turn-in NPC")
		local reward = Quests.turnIn(data, "first_lesson", "professor_sorrel")
		T.truthy(reward, "turned in")
		T.equal((reward :: any).items.apprentice_wand, 1, "wand given")
		T.equal(data.inventory.apprentice_wand, 1, "wand owned")
		T.equal(Quests.status(data, "first_lesson"), "Complete", "complete")

		T.truthy(Quests.accept(data, "restless_wood"), "accept 2")
		Quests.onEvent(data, { kind = "Visit", zone = "hollowmere_wood" })
		T.equal(Quests.forNpc(data, "warden_bramble")[1].action, "TurnIn", "warden completes it")
		T.truthy(Quests.turnIn(data, "restless_wood", "warden_bramble"), "turned in 2")

		T.truthy(Quests.accept(data, "hollow_sentinel"), "accept 3")
		Quests.onEvent(data, { kind = "Defeat", enemy = "hollow_sentinel" })
		T.truthy(Quests.turnIn(data, "hollow_sentinel", "warden_bramble"), "turned in 3")

		T.equal(Quests.status(data, "echoes_in_the_ruins"), if data.level >= 3 then "Available" else "Locked", "4")
		data.level = math.max(data.level, 3)
		T.truthy(Quests.accept(data, "echoes_in_the_ruins"), "accept 4")
		Quests.onEvent(data, { kind = "Visit", zone = "sunken_ruins" })
		T.equal(data.quests.echoes_in_the_ruins.step, 1, "steps go in order: ruins too early")
		for _ = 1, 3 do
			Quests.onEvent(data, { kind = "Defeat", enemy = "hollow_sentinel" })
		end
		T.equal(data.quests.echoes_in_the_ruins.step, 2, "three wins")
		Quests.onEvent(data, { kind = "Visit", zone = "sunken_ruins" })
		T.truthy(Quests.turnIn(data, "echoes_in_the_ruins", "warden_bramble"), "turned in 4")
		T.equal(next(data.quests), nil, "nothing active")
	end)

	T.test("quest rewards can't be paid twice", function()
		local data = student()
		Quests.accept(data, "first_lesson")
		Quests.onEvent(data, { kind = "TalkTo", npc = "archivist_quill" })
		T.truthy(Quests.turnIn(data, "first_lesson", "professor_sorrel"), "first time")
		local glimmer = data.currency
		T.equal((Quests.turnIn(data, "first_lesson", "professor_sorrel")), nil, "second turn-in")
		T.equal((Quests.accept(data, "first_lesson")), false, "can't take it again")
		-- A save where the quest is somehow active again after completion (old server): migration drops it.
		local raw = table.clone(data) :: any
		raw.quests = { first_lesson = { step = 2, progress = 0 } }
		local migrated = Profile.migrate(raw, 0) :: Profile.ProfileData
		T.equal(migrated.quests.first_lesson, nil, "completed quest not active after load")
		T.equal(data.currency, glimmer, "no extra Glimmer")
	end)

	T.test("quests need a school, the level and room in the quest log", function()
		local data = Profile.new(0)
		T.equal(Quests.status(data, "first_lesson"), "Locked", "no school")
		data = student()
		data.claimed["quest:hollow_sentinel"] = true
		T.equal(Quests.status(data, "echoes_in_the_ruins"), "Locked", "level 1")
		T.equal((Quests.accept(data, "made_up")), false, "unknown")
	end)
end
