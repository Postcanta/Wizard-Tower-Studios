--!strict
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressState = require("../src/client/UI/ProgressState")

-- Builds a real server view from a profile, so the client is tested against what the server sends.
local function update(seq: number, data: Profile.ProfileData, extra: { [string]: any }?): any
	local u: any = { protocolVersion = 1, seq = seq, view = ProgressHub.view(data) }
	for k, v in extra or {} do
		u[k] = v
	end
	return u
end

return function(T)
	T.test("G27: at the max level the badge shows the school's title, and the level-up names it", function()
		local s = ProgressState.new()
		s.view = { level = 9, school = "Ember", xp = 0, xpToNext = 1000, currency = 0 } :: any
		T.equal(ProgressState.title(s.view :: any), nil)
		s.view = { level = 10, school = "Glacier", xp = 0, currency = 0 } :: any
		T.equal((ProgressState.badge(s) :: any).xpText, "Master of Glacier")
	end)

	T.test("G26: the level-up line names the growth, and the Items tab shows battle stats", function()
		T.equal(ProgressState.growthLine(4, 5), "+10 max health, +1 starting energy")
		T.equal(ProgressState.growthLine(1, 3), "+20 max health")
		T.equal(ProgressState.growthLine(5, 5), nil)
		local s = ProgressState.new()
		T.equal(ProgressState.battleStatsText(s), nil, "nothing before the first update")
		s.view = { battleStats = { health = 790, energy = 3, power = 12 } } :: any
		T.equal(ProgressState.battleStatsText(s), "In battle: 790 health  ·  3 energy at the start  ·  +12% power")
		s.view = { battleStats = { health = 700, energy = 2, power = 0 } } :: any
		T.equal(ProgressState.battleStatsText(s), "In battle: 700 health  ·  2 energy at the start")
	end)

	T.test("first join without a school opens the picker; 'decide later' keeps it closed", function()
		local s = ProgressState.new()
		local data = Profile.new(0)
		ProgressState.applyUpdate(s, update(1, data), 0)
		T.truthy(s.picker.open, "picker opens")
		T.equal(ProgressState.confirmSchool(s), nil, "nothing picked yet")
		ProgressState.chooseSchoolCard(s, "Shadow")
		T.equal(s.picker.choice, nil, "not a school")
		ProgressState.chooseSchoolCard(s, "Glacier")
		local request = ProgressState.confirmSchool(s) :: any
		T.equal(request.kind, "ChooseSchool", "request")
		T.equal(request.school, "Glacier", "school")
		ProgressState.decideLater(s)
		ProgressState.applyUpdate(s, update(2, data), 1)
		T.truthy(not s.picker.open, "stays closed after 'later'")
		ProgressState.reopenPicker(s)
		T.truthy(s.picker.open, "badge button reopens it")
		Profile.chooseSchool(data, "Glacier")
		ProgressState.applyUpdate(s, update(3, data), 2)
		T.truthy(not s.picker.open, "closes once the server has the school")
		-- P10j: an autoclicker on the button sends one request, then waits for the answer (or 5 s if it was lost).
		local p = ProgressState.new()
		local fresh = Profile.new(0)
		ProgressState.applyUpdate(p, update(1, fresh), 0)
		ProgressState.chooseSchoolCard(p, "Ember")
		local sent = 0
		for i = 0, 99 do
			if ProgressState.confirmSchool(p, 10 + i * 0.02) then
				sent += 1
			end
		end
		T.equal(sent, 1, "100 clicks in 2 s send one request")
		T.truthy(ProgressState.choosingSchool(p, 12), "the button shows it is waiting")
		ProgressState.expireSchoolWait(p, 14.9)
		T.truthy(ProgressState.choosingSchool(p, 14.9), "still waiting before 5 s")
		ProgressState.expireSchoolWait(p, 15.1)
		T.truthy(ProgressState.confirmSchool(p, 15.1) ~= nil, "no answer in 5 s: the button can send again")
		ProgressState.applyUpdate(p, update(2, fresh, { reason = "school already chosen" }), 15.2)
		T.truthy(not ProgressState.choosingSchool(p, 15.3), "any answer ends the wait")
		T.equal(ProgressState.wizardOf("Ember"), "an Ember wizard", "an Ember")
		T.equal(ProgressState.wizardOf("Glacier"), "a Glacier wizard", "a Glacier")
		T.equal(#ProgressState.starterSpells("Tempest"), 3, "Tempest starter spells listed")
		local ember = ProgressState.schoolSpells("Ember")
		T.equal(
			#ember,
			9,
			"only spells that unlock sooner are listed (Serpent; Kindle and Inferno Wyrm, G27; Stoke and Hearthfire, G29; Wildfire Mark, G36; Kindled Heart, G41; Phoenix Rite, G44; Purifying Flame, P9)"
		)
		T.equal(ember[1], "Flame Serpent at level 1 (others 5)", "sooner for Ember students")
		T.equal(
			#ProgressState.schoolSpells("Tempest"),
			9,
			"Tempest has nine (Ball Lightning, G27; Static Hex, G29; Spellbreaker, G35; Storm Charge, G39; Thunderclap, G43; Chain Surge and Conductive Mark, P3)"
		)
	end)

	T.test("old updates are ignored; rewards and level-ups become messages that expire", function()
		local s = ProgressState.new()
		local data = Profile.new(0)
		Profile.chooseSchool(data, "Ember")
		ProgressState.applyUpdate(s, update(5, data), 0)
		local version = s.version
		ProgressState.applyUpdate(s, update(4, data), 0)
		T.equal(s.version, version, "older seq ignored")
		local reward = { xp = 45, currency = 12, levelsGained = 1, newLevel = 2, items = { hollow_shard = 1 } }
		ProgressState.applyUpdate(s, update(6, data, { reward = reward }), 10)
		local toasts = ProgressState.toasts(s, 10)
		T.equal(#toasts, 2, "reward and level-up")
		T.equal(toasts[1].lines[1], "+45 XP  ·  +12 Glimmer  ·  Hollow Shard", "reward line")
		T.equal(toasts[2].lines[1], "Level 2!  +10 max health", "level up")
		T.equal(#ProgressState.toasts(s, 10 + ProgressState.ToastSeconds), 1, "reward gone, level-up lasts longer")
		T.equal(#ProgressState.toasts(s, 100), 0, "all gone")
		ProgressState.applyUpdate(s, update(7, data, { reason = "not owned" }), 0)
		T.equal(s.toasts[1].kind, "Problem", "refusals show too")
		T.equal(ProgressState.rewardLine({ xp = 0, currency = 0, items = {} }), nil, "empty reward: no message")
	end)

	T.test("deck editing follows the same rules as the server", function()
		local s = ProgressState.new()
		local data = Profile.new(0)
		Profile.chooseSchool(data, "Ember") -- starter: 2 Flame Serpent, 3 Cinder Bolt, 2 Crystal Barrier
		ProgressState.applyUpdate(s, update(1, data), 0)
		ProgressState.openSpellbook(s, "Deck")
		local status = ProgressState.deckStatus(s)
		T.equal(status.total, 7, "seven cards")
		T.truthy(not status.canSave, "unchanged: nothing to save")
		local lance
		for _, row in ProgressState.spellRows(s) do
			if row.spellId == "glacier_frost_lance" then
				lance = row
			end
		end
		T.truthy(lance and not lance.unlocked and lance.lockText == "Level 4", "Glacier's lance locked until 4")
		ProgressState.changeCopies(s, "glacier_frost_lance", 1)
		T.equal(s.spellbook.draft.glacier_frost_lance, nil, "can't add a locked spell")
		ProgressState.changeCopies(s, "ember_cinder_bolt", 1)
		T.equal(s.spellbook.draft.ember_cinder_bolt, 3, "max 3 copies")
		ProgressState.changeCopies(s, "glacier_crystal_barrier", -1)
		ProgressState.changeCopies(s, "glacier_crystal_barrier", -1)
		status = ProgressState.deckStatus(s)
		T.equal(status.message, "Add 1 more", "too small says how many")
		T.equal(ProgressState.saveDeck(s), nil, "can't save a short deck")
		ProgressState.changeCopies(s, "glacier_crystal_barrier", 1)
		ProgressState.changeCopies(s, "glacier_crystal_barrier", 1)
		T.equal(ProgressState.saveDeck(s), nil, "back to saved deck: nothing to save")

		data.level = 4
		ProgressState.applyUpdate(s, update(2, data), 0)
		ProgressState.changeCopies(s, "glacier_frost_lance", 1)
		ProgressState.changeCopies(s, "glacier_frost_lance", 1)
		local request = ProgressState.saveDeck(s) :: any
		T.equal(request.kind, "SetDeck", "save")
		T.equal(request.deck.glacier_frost_lance, 2, "draft sent")
		T.truthy((Profile.validateDeck(data, request.deck)), "server would accept it")
	end)

	T.test("items: equip what you can, see why you can't, unequip what you wear", function()
		local s = ProgressState.new()
		local data = Profile.new(0)
		Profile.chooseSchool(data, "Glacier")
		data.inventory = { apprentice_wand = 1, warden_cloak = 1, hollow_shard = 3 }
		ProgressState.applyUpdate(s, update(1, data), 0)
		local rows = {}
		for _, row in ProgressState.itemRows(s) do
			rows[row.itemId] = row
		end
		T.truthy(rows.apprentice_wand.canEquip, "wand")
		T.equal(rows.warden_cloak.reason, "needs level 2", "cloak level")
		T.equal(rows.hollow_shard.count, 3, "shards listed")
		T.truthy(not rows.hollow_shard.canEquip, "shards aren't equipment")
		T.equal((ProgressState.tapItem(s, "apprentice_wand") :: any).kind, "Equip", "equip request")
		T.equal(ProgressState.tapItem(s, "warden_cloak"), nil, "no request for a locked item")
		data.equipped.Wand = "apprentice_wand"
		ProgressState.applyUpdate(s, update(2, data), 0)
		local unequip = ProgressState.tapItem(s, "apprentice_wand") :: any
		T.equal(unequip.kind, "Unequip", "unequip")
		T.equal(unequip.slot, "Wand", "slot")
	end)

	T.test("badge: level, XP bar and Glimmer", function()
		local s = ProgressState.new()
		T.equal(ProgressState.badge(s), nil, "nothing before the first update")
		local data = Profile.new(0)
		data.xp, data.currency = 45, 12
		ProgressState.applyUpdate(s, update(1, data), 0)
		local badge = ProgressState.badge(s) :: any
		T.equal(badge.level, "Level 1")
		T.equal(badge.xpText, "45 / 100 XP")
		T.equal(badge.xpFraction, 0.45)
		T.equal(badge.currency, "12 Glimmer")
	end)

	T.test("dialogue and quests: the first lesson end to end against the real server hub", function()
		local data = Profile.new(0)
		Profile.chooseSchool(data, "Ember")
		local now = 100
		local s = ProgressState.new()
		local hub = ProgressHub.new({
			net = {
				fire = function(_, _, payload)
					ProgressState.applyUpdate(s, payload, now)
				end,
			},
			getProfile = function()
				return data
			end,
			roll = function()
				return 0.5
			end,
			clock = function()
				return now
			end,
		})
		local me = { UserId = 1, DisplayName = "Me" }
		local function tap(id: string)
			now += 1
			local request = ProgressState.tapDialogue(s, id)
			if request then
				ProgressHub.onRequest(hub, me, request)
			end
		end
		local function choiceIds(): { string }
			local ids = {}
			for _, c in (ProgressState.dialogueView(s) :: any).choices do
				table.insert(ids, c.id)
			end
			return ids
		end
		ProgressHub.sendUpdate(hub, me, nil, nil)
		-- P10l: a quest to start shows too (was nil until accepted): new players had nothing to follow.
		T.equal(ProgressState.tracker(s), "First Lesson: Talk to Professor Sorrel to start", "how to start")
		T.equal(ProgressState.questRows(s)[1].objective, "Talk to Professor Sorrel to start", "log says how to start")

		ProgressHub.talkTo(hub, me, "professor_sorrel")
		local v = ProgressState.dialogueView(s) :: any
		T.equal(v.name, "Professor Sorrel", "dialogue opens")
		T.equal(table.concat(choiceIds(), ","), "quest:first_lesson,close", "quest and goodbye")
		tap("quest:first_lesson")
		T.equal(table.concat(choiceIds(), ","), "next,back", "two lines of offer")
		tap("next")
		T.equal(table.concat(choiceIds(), ","), "accept,back", "then accept")
		T.truthy(string.find((ProgressState.dialogueView(s) :: any).text, "First Lesson:", 1, true), "summary shown")
		tap("accept")
		T.equal(s.dialogue.questId, nil, "back to the list after accepting")
		T.equal(ProgressState.tracker(s), "First Lesson: Talk to Archivist Quill", "tracker")
		T.equal(s.toasts[#s.toasts].lines[2], "Quest accepted", "accepted message")

		ProgressHub.talkTo(hub, me, "archivist_quill")
		T.equal((ProgressState.dialogueView(s) :: any).name, "Archivist Quill", "new NPC")
		T.equal(table.concat(choiceIds(), ","), "close", "Quill has nothing to offer")
		T.equal(ProgressState.tracker(s), "First Lesson: Return to Professor Sorrel", "step done")
		T.equal(s.toasts[#s.toasts].lines[2], "Return to Professor Sorrel", "step message")
		tap("close")
		T.equal(ProgressState.dialogueView(s), nil, "closed")

		now += 5
		ProgressHub.talkTo(hub, me, "professor_sorrel")
		tap("quest:first_lesson")
		T.equal(table.concat(choiceIds(), ","), "turnin,back", "hand in")
		tap("turnin")
		T.equal(data.currency, 20, "paid by the server")
		local kinds = {}
		for _, toast in s.toasts do
			kinds[toast.kind] = true
		end
		T.truthy(kinds.Reward and kinds.Quest, "reward and quest messages")
		T.equal(ProgressState.questRows(s)[1].id, "restless_wood", "next quest first in the log")
		T.equal(choiceIds()[1], "quest:restless_wood", "Sorrel offers the next quest")
		T.equal(ProgressState.tapDialogue(s, "accept"), nil, "accept needs a quest picked")
	end)

	T.test("quest log rows, objective text and panels", function()
		local data = Profile.new(0)
		Profile.chooseSchool(data, "Glacier")
		data.claimed["quest:first_lesson"] = true
		data.claimed["quest:restless_wood"] = true
		data.quests.hollow_sentinel = { step = 1, progress = 0 }
		local s = ProgressState.new()
		ProgressState.applyUpdate(s, update(1, data), 0)
		local rows = ProgressState.questRows(s)
		T.equal(rows[1].objective, "Defeat Hollow Sentinel (0/1)", "defeat objective")
		T.equal(rows[1].statusText, "Under way", "status text")
		T.equal(rows[#rows].status, "Complete", "finished quests last")
		ProgressState.openSpellbook(s, nil)
		ProgressState.openQuestLog(s)
		T.truthy(s.questLog.open and not s.spellbook.open, "one panel at a time")
		ProgressState.closeQuestLog(s)
		T.truthy(not s.questLog.open, "closed")
		T.equal(
			ProgressState.objectiveText({ id = "echoes_in_the_ruins", status = "Active", step = 2, progress = 0 }),
			"Go to Sunken Ruins",
			"visit objective"
		)
	end)

	T.test("U21: new spells at a level-up are named, marked NEW, and cleared once the deck has been seen", function()
		local s = ProgressState.new()
		local data = Profile.new(0)
		ProgressState.applyUpdate(s, update(1, data), 0)
		Profile.chooseSchool(data, "Ember")
		ProgressState.applyUpdate(s, update(2, data), 0)
		T.equal(ProgressState.hasNewSpells(s), false, "picking a school isn't news")
		T.equal(#s.toasts, 0, "no message for the starter spells")

		data.level = 2
		ProgressState.applyUpdate(s, update(3, data, { reward = { xp = 80, levelsGained = 1, newLevel = 2 } }), 10)
		local levelUp
		for _, toast in s.toasts do
			if toast.kind == "LevelUp" then
				levelUp = toast
			end
		end
		T.equal(levelUp.lines[1], "Level 2!  +10 max health", "says what the level gave (G26)")
		T.equal(levelUp.lines[2], "New spells: Static Strike, Stoke", "names the spells (Stoke: G29)")
		T.equal(levelUp.lines[3], "Add them to your deck in the Spellbook.", "and says where")
		T.truthy(ProgressState.hasNewSpells(s), "Spellbook button tagged")

		ProgressState.openSpellbook(s, "Items")
		ProgressState.closeSpellbook(s)
		T.truthy(ProgressState.hasNewSpells(s), "looking at items doesn't clear it")
		ProgressState.openSpellbook(s, nil)
		T.equal(s.spellbook.tab, "Deck", "the button opens on the deck while there's news")
		local marked = {}
		for _, row in ProgressState.spellRows(s) do
			if row.isNew then
				table.insert(marked, row.spellId)
			end
		end
		table.sort(marked)
		T.equal(
			table.concat(marked, ","),
			"ember_stoke,tempest_static_strike",
			"only the new spells are marked (Stoke: G29)"
		)
		ProgressState.closeSpellbook(s)
		T.equal(ProgressState.hasNewSpells(s), false, "cleared once the deck was seen")

		data.level = 4
		ProgressState.applyUpdate(s, update(4, data), 20)
		T.equal(
			s.toasts[#s.toasts].lines[1],
			"New spells: Frost Lance, Kindle, Inferno Wyrm, Hearthfire, Bloom, Wind Veil", -- Hearthfire: G29. Bloom: P5. Wind Veil: P6
			"unlocks without a reward still get a message"
		)
	end)
end
