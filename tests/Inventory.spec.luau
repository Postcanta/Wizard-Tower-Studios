--!strict
local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local ItemConfig = require("@game/ReplicatedStorage/Shared/Progression/ItemConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local Rewards = require("@game/ReplicatedStorage/Shared/Progression/Rewards")

local function student(school: string): Profile.ProfileData
	local data = Profile.new(0)
	Profile.chooseSchool(data, school)
	return data
end

return function(T)
	T.test("item config: ids unique, equipment has a slot and sane numbers", function()
		local ids = {}
		for _, item in ItemConfig.All do
			T.truthy(not ids[item.id], `{item.id} unique`)
			ids[item.id] = true
			T.truthy(item.maxStack >= 1, `{item.id} stack`)
			if item.slot then
				T.truthy(table.find(ItemConfig.Slots, item.slot), `{item.id} slot`)
				T.equal(item.maxStack, 1, `{item.id} equipment does not stack`)
			end
		end
	end)

	T.test("adding items respects stacks and the inventory limit", function()
		local data = student("Ember")
		T.equal(Inventory.add(data, "apprentice_wand", 1), 1, "wand")
		T.equal(Inventory.add(data, "apprentice_wand", 1), 0, "second wand: stack of 1")
		T.equal(Inventory.add(data, "hollow_shard", 120), 99, "shards capped at 99")
		T.equal(Inventory.add(data, "made_up", 1), 0, "unknown item")
		T.equal(Inventory.add(data, "hollow_shard", -1), 0, "negative")
		T.truthy(Inventory.remove(data, "hollow_shard", 9), "remove 9")
		T.equal(Inventory.count(data, "hollow_shard"), 90, "90 left")
		T.truthy(not Inventory.remove(data, "hollow_shard", 91), "can't remove more than owned")
	end)

	T.test("equipment: owned, right level, right school; bonuses add up", function()
		local data = student("Glacier")
		T.equal((Inventory.equip(data, "apprentice_wand")), false, "not owned")
		Inventory.add(data, "apprentice_wand", 1)
		Inventory.add(data, "warden_cloak", 1)
		Inventory.add(data, "glacier_focus", 1)
		Inventory.add(data, "ember_focus", 1)
		T.truthy(Inventory.equip(data, "apprentice_wand"), "wand")
		T.equal((Inventory.equip(data, "warden_cloak")), false, "cloak needs level 2")
		data.level = 3
		T.truthy(Inventory.equip(data, "warden_cloak"), "cloak at 3")
		T.equal((Inventory.equip(data, "ember_focus")), false, "other school's focus")
		T.truthy(Inventory.equip(data, "glacier_focus"), "own focus replaces the wand")
		T.equal(data.equipped.Wand, "glacier_focus", "slot")
		local bonus = Inventory.bonuses(data)
		T.equal(bonus.health, 60, "health")
		T.equal(bonus.power, 12, "power")
		T.equal((Inventory.equip(data, "hollow_shard")), false, "not equipment")
		Inventory.remove(data, "warden_cloak", 1)
		T.equal(data.equipped.Robe, nil, "removing an item unequips it")
	end)

	T.test("battle rewards: wins pay XP, Glimmer and drops; losses pay nothing", function()
		local data = student("Tempest")
		local summary = Rewards.battleFinished(data, "hollow_sentinel", true, function()
			return 0.1
		end)
		T.equal(summary.xp, 45, "xp")
		T.equal(summary.currency, 12, "glimmer")
		T.equal(summary.items.hollow_shard, 1, "drop")
		T.equal(data.stats.battlesWon, 1, "won")
		local noDrop = Rewards.battleFinished(data, "hollow_sentinel", true, function()
			return 0.9
		end)
		T.equal(noDrop.items.hollow_shard, nil, "drop missed")
		local lost = Rewards.battleFinished(data, "hollow_sentinel", false, function()
			return 0
		end)
		T.equal(lost.xp + lost.currency, 0, "nothing for a loss")
		T.equal(data.stats.battlesLost, 1, "lost")
		T.equal(data.level, 1, "90 XP: still level 1")
		Rewards.battleFinished(data, "hollow_sentinel", true, function()
			return 0.9
		end)
		T.equal(data.level, 2, "135 XP: level 2")
	end)

	T.test("G27: level rewards pay once, at levels 6 and 9", function()
		local data = student("Ember")
		data.level = 5
		local summary = Rewards.grant(data, { xp = 400 })
		T.equal(data.level, 6)
		T.equal(summary.items.adept_robe, 1, "robe at level 6, shown in the reward line")
		T.equal(data.inventory.adept_robe, 1)
		data.level = 5 -- even passing level 6 again pays nothing more
		Rewards.grant(data, { xp = 400 })
		T.equal(data.inventory.adept_robe, 1, "paid once")
		Rewards.grant(data, { xp = 520 + 660 + 820 })
		T.equal(data.level, 9)
		T.equal(data.inventory.scholar_hat, 1, "hat at level 9")
		for _, reward in ProgressionConfig.LevelRewards do
			for itemId in reward.items do
				T.truthy(ItemConfig.get(itemId), `{itemId} exists`)
			end
		end
	end)

	T.test("G28: saves already past a reward level get it once when they load", function()
		local data = student("Glacier")
		data.level = 7 -- reached level 6 before G27
		local summary = Rewards.catchUpLevelRewards(data) :: any
		T.equal(summary.items.adept_robe, 1, "the robe they missed")
		T.equal(summary.items.scholar_hat, nil, "not the level 9 hat")
		T.equal(data.inventory.adept_robe, 1)
		T.equal(Rewards.catchUpLevelRewards(data), nil, "nothing the second time")
		local fresh = student("Ember")
		T.equal(Rewards.catchUpLevelRewards(fresh), nil, "level 1: nothing owed")
		Rewards.grant(fresh, { xp = 100 + 150 + 220 + 300 + 400 })
		T.equal(fresh.level, 6)
		T.equal(Rewards.catchUpLevelRewards(fresh), nil, "paid at level-up already, not again")
		T.equal(fresh.inventory.adept_robe, 1)
	end)

	T.test("one-time rewards pay once", function()
		local data = student("Ember")
		T.truthy(Rewards.grantOnce(data, "first_clear:wood", { currency = 50 }), "first")
		T.equal(Rewards.grantOnce(data, "first_clear:wood", { currency = 50 }), nil, "second")
		T.equal(data.currency, 50, "paid once")
	end)

	T.test("profile version 1 saves upgrade to version 2; bad items and equipment are dropped", function()
		local v1 = {
			version = 1,
			school = "Ember",
			level = 2,
			xp = 10,
			currency = 30,
			deck = { ember_cinder_bolt = 3, glacier_crystal_barrier = 3 },
			stats = { battlesWon = 2, battlesLost = 1 },
			claimed = {},
			createdAt = 5,
		}
		local data = Profile.migrate(v1, 0) :: Profile.ProfileData
		T.equal(data.version, 2, "upgraded")
		T.equal(data.level, 2, "kept")
		T.truthy(data.inventory and data.equipped and data.quests, "new fields")

		local messy = Profile.migrate({
			version = 2,
			school = "Ember",
			level = 1,
			inventory = { hollow_shard = 500, apprentice_wand = 1, made_up = 3 },
			equipped = { Wand = "apprentice_wand", Robe = "warden_cloak", Hat = "apprentice_wand" },
			quests = { first_lesson = { step = 9, progress = -2 }, made_up = { step = 1, progress = 0 } },
		}, 0) :: Profile.ProfileData
		T.equal(messy.inventory.hollow_shard, 99, "stack clamped")
		T.equal(messy.inventory.made_up, nil, "unknown item dropped")
		T.equal(messy.equipped.Wand, "apprentice_wand", "owned wand kept")
		T.equal(messy.equipped.Robe, nil, "unowned cloak dropped")
		T.equal(messy.equipped.Hat, nil, "wand in the hat slot dropped")
		T.equal(messy.quests.first_lesson.step, 2, "step clamped to ready")
		T.equal(messy.quests.first_lesson.progress, 0, "progress clamped")
		T.equal(messy.quests.made_up, nil, "unknown quest dropped")
	end)
end
