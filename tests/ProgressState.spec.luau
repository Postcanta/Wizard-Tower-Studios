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
		T.equal(#ProgressState.starterSpells("Tempest"), 3, "Tempest starter spells listed")
		local ember = ProgressState.schoolSpells("Ember")
		T.equal(#ember, 1, "only spells that unlock sooner are listed")
		T.equal(ember[1], "Flame Serpent at level 3 (others 5)", "sooner for Ember students")
		T.equal(#ProgressState.schoolSpells("Tempest"), 2, "Tempest has two")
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
		T.equal(toasts[2].lines[1], "Level 2!", "level up")
		T.equal(#ProgressState.toasts(s, 10 + ProgressState.ToastSeconds), 1, "reward gone, level-up lasts longer")
		T.equal(#ProgressState.toasts(s, 100), 0, "all gone")
		ProgressState.applyUpdate(s, update(7, data, { reason = "not owned" }), 0)
		T.equal(s.toasts[1].kind, "Problem", "refusals show too")
		T.equal(ProgressState.rewardLine({ xp = 0, currency = 0, items = {} }), nil, "empty reward: no message")
	end)

	T.test("deck editing follows the same rules as the server", function()
		local s = ProgressState.new()
		local data = Profile.new(0)
		Profile.chooseSchool(data, "Ember") -- starter: 3 Cinder Bolt, 3 Crystal Barrier
		ProgressState.applyUpdate(s, update(1, data), 0)
		ProgressState.openSpellbook(s, "Deck")
		local status = ProgressState.deckStatus(s)
		T.equal(status.total, 6, "six cards")
		T.truthy(not status.canSave, "unchanged: nothing to save")
		local serpent
		for _, row in ProgressState.spellRows(s) do
			if row.spellId == "ember_flame_serpent" then
				serpent = row
			end
		end
		T.truthy(serpent and not serpent.unlocked and serpent.lockText == "Level 3", "serpent locked until 3")
		ProgressState.changeCopies(s, "ember_flame_serpent", 1)
		T.equal(s.spellbook.draft.ember_flame_serpent, nil, "can't add a locked spell")
		ProgressState.changeCopies(s, "ember_cinder_bolt", 1)
		T.equal(s.spellbook.draft.ember_cinder_bolt, 3, "max 3 copies")
		ProgressState.changeCopies(s, "ember_cinder_bolt", -1)
		status = ProgressState.deckStatus(s)
		T.equal(status.message, "Add 1 more", "too small says how many")
		T.equal(ProgressState.saveDeck(s), nil, "can't save a short deck")
		ProgressState.changeCopies(s, "ember_cinder_bolt", 1)
		T.equal(ProgressState.saveDeck(s), nil, "back to saved deck: nothing to save")

		data.level = 3
		ProgressState.applyUpdate(s, update(2, data), 0)
		ProgressState.changeCopies(s, "ember_flame_serpent", 1)
		ProgressState.changeCopies(s, "ember_flame_serpent", 1)
		local request = ProgressState.saveDeck(s) :: any
		T.equal(request.kind, "SetDeck", "save")
		T.equal(request.deck.ember_flame_serpent, 2, "draft sent")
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
end
