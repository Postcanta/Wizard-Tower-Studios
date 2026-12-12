--!strict
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")

type Sent = { userId: number, remote: string, payload: any }
type World = {
	hub: BattleHub.Hub,
	progress: ProgressHub.Hub,
	profiles: { [number]: Profile.ProfileData },
	sent: { Sent },
	now: number,
}

local function player(userId: number): BattleHub.PlayerRef
	return { UserId = userId, DisplayName = `Player{userId}` }
end

local function makeWorld(): World
	local w: World = { profiles = {}, sent = {}, now = 100 } :: any
	local net = {
		fire = function(p, remote, payload)
			table.insert(w.sent, { userId = p.UserId, remote = remote, payload = payload })
		end,
	}
	w.progress = ProgressHub.new({
		net = net,
		getProfile = function(p)
			return w.profiles[p.UserId]
		end,
		roll = function()
			return 0.1 -- drops always land
		end,
		clock = function()
			return w.now
		end,
	})
	local counter = 0
	w.hub = BattleHub.new({
		net = net,
		clock = function()
			return w.now
		end,
		rng = function(min: number, max: number): number
			counter += 1
			return min + (counter * 7919) % (max - min + 1)
		end,
		makeRules = CombatRules.new,
		enemy = { id = "E1", displayName = "Hollow Sentinel" },
		enemyKind = "hollow_sentinel",
		loadoutFor = function(p)
			return ProgressHub.loadout(w.progress, p)
		end,
		onFinished = function(p, won, enemyKind, fightId)
			ProgressHub.battleFinished(w.progress, p, won, enemyKind, fightId)
		end,
	})
	return w
end

local function updates(w: World, userId: number): { ProgressTypes.Update }
	local list = {}
	for _, s in w.sent do
		if s.userId == userId and s.remote == ProgressTypes.Remotes.Update then
			table.insert(list, s.payload)
		end
	end
	return list
end

-- Knock the enemy out and let the round end: the battle finishes in a Victory.
local function win(w: World, battle: any, players: { BattleHub.PlayerRef })
	battle.byId.E1.health = 0
	for _, p in players do
		w.now += 0.5
		BattleHub.onRequest(w.hub, p, { kind = "Pass", battleId = battle.id, round = battle.round })
	end
end

local function student(school: string): Profile.ProfileData
	local data = Profile.new(0)
	Profile.chooseSchool(data, school)
	return data
end

return function(T)
	T.test("a won battle pays each connected player once and moves their Defeat quests on", function()
		local w = makeWorld()
		local a, b = player(1), player(2)
		w.profiles[1], w.profiles[2] = student("Ember"), student("Glacier")
		w.profiles[1].claimed["quest:restless_wood"] = true
		w.profiles[1].claimed["quest:first_lesson"] = true
		T.truthy(Quests.accept(w.profiles[1], "hollow_sentinel"), "quest accepted")
		local battle = BattleHub.startBattle(w.hub, { a, b }) :: any
		win(w, battle, { a, b })
		T.equal(battle.phase, "Finished", "battle over")
		for _, id in { 1, 2 } do
			local list = updates(w, id)
			T.equal(#list, 1, `one update for {id}`)
			T.equal(list[1].reward.xp, 45, `xp for {id}`)
			T.equal(list[1].reward.items.hollow_shard, 1, `drop for {id}`)
			T.equal(w.profiles[id].stats.battlesWon, 1, `won for {id}`)
		end
		T.equal(Quests.status(w.profiles[1], "hollow_sentinel"), "ReadyToTurnIn", "quest moved on")
		-- A repeated callback for the same fight pays nothing more.
		ProgressHub.battleFinished(w.progress, a, true, "hollow_sentinel", `{battle.id}#1`)
		T.equal(w.profiles[1].currency, 12, "paid once")
	end)

	T.test("a player who left before the end gets nothing; a rematch is a new fight", function()
		local w = makeWorld()
		local a, b = player(1), player(2)
		w.profiles[1], w.profiles[2] = student("Ember"), student("Tempest")
		local battle = BattleHub.startBattle(w.hub, { a, b }) :: any
		BattleHub.onPlayerRemoving(w.hub, b)
		win(w, battle, { a })
		T.equal(#updates(w, 2), 0, "away player not paid")
		T.equal(w.profiles[1].stats.battlesWon, 1, "present player paid")
		BattleHub.onPlayerAdded(w.hub, b)
		w.now += 0.5
		BattleHub.onRequest(w.hub, a, { kind = "Rematch", battleId = battle.id })
		w.now += 0.5
		BattleHub.onRequest(w.hub, b, { kind = "Rematch", battleId = battle.id })
		T.equal(battle.phase, "Planning", "rematch started")
		win(w, battle, { a, b })
		T.equal(w.profiles[1].stats.battlesWon, 2, "second fight paid")
		T.equal(w.profiles[2].stats.battlesWon, 1, "returning player paid for the rematch")
	end)

	T.test("battles use the player's saved deck and equipment bonuses", function()
		local w = makeWorld()
		local a = player(1)
		local data = student("Glacier")
		data.level = 3
		Inventory.add(data, "warden_cloak", 1)
		Inventory.add(data, "glacier_focus", 1)
		Inventory.equip(data, "warden_cloak")
		Inventory.equip(data, "glacier_focus")
		w.profiles[1] = data
		local battle = BattleHub.startBattle(w.hub, { a }) :: any
		local me = battle.byId.P1
		T.equal(me.maxHealth, 780, "700 + 20 for level 3 + 60 from the cloak")
		T.equal(me.energy, 2, "no extra energy before level 5")
		local cards = #me.deck + #me.hand + #me.discard
		T.equal(cards, 7, "Glacier starter deck: 7 cards, not the 12-card prototype deck")
		for _, list in { me.deck, me.hand } do
			for _, card in list do
				T.truthy(data.deck[card.spellId], `{card.spellId} is in the saved deck`)
			end
		end
		T.equal(CombatRules.boosted(me, 100), 112, "power +12%")
	end)

	T.test("G26: levels add 10 health each and 1 starting energy from level 5; the view shows the totals", function()
		for _, case in
			{
				{ level = 1, health = 700, energy = 2 },
				{ level = 5, health = 740, energy = 3 },
				{ level = 10, health = 790, energy = 3 },
			}
		do
			local w = makeWorld()
			local a = player(1)
			local data = student("Ember")
			data.level = case.level
			w.profiles[1] = data
			local battle = BattleHub.startBattle(w.hub, { a }) :: any
			local me = battle.byId.P1
			T.equal(me.maxHealth, case.health, `level {case.level} health`)
			T.equal(me.energy, case.energy, `level {case.level} energy in round 1`)
			local stats = ProgressHub.view(data).battleStats
			T.equal(stats.health, case.health, "the view matches the battle")
			T.equal(stats.energy, case.energy)
			T.equal(stats.power, 0)
		end
	end)

	T.test("players without a school (or a profile) use the prototype deck", function()
		local w = makeWorld()
		w.profiles[1] = Profile.new(0)
		local battle = BattleHub.startBattle(w.hub, { player(1), player(2) }) :: any
		for _, id in { "P1", "P2" } do
			local p = battle.byId[id]
			T.equal(#p.deck + #p.hand + #p.discard, 12, `{id} prototype deck`)
			T.equal(p.maxHealth, 700, `{id} base health`)
		end
	end)

	T.test("requests: pick a school, set a deck, equip; refusals say why", function()
		local w = makeWorld()
		local a = player(1)
		w.profiles[1] = Profile.new(0)
		local function send(payload: any): ProgressTypes.Update
			w.now += 1
			ProgressHub.onRequest(w.progress, a, payload)
			local list = updates(w, 1)
			return list[#list]
		end
		local u = send({ kind = "ChooseSchool", school = "Tempest" })
		T.equal(u.view.school, "Tempest", "school picked")
		T.equal(u.reason, nil, "no refusal")
		T.equal(send({ kind = "ChooseSchool", school = "Ember" }).reason, "school already chosen", "only once")
		T.truthy(
			send({ kind = "SetDeck", deck = { tempest_thunder_drake = 3, ember_cinder_bolt = 3 } }).reason,
			"locked"
		)
		u = send({ kind = "SetDeck", deck = { tempest_static_strike = 3, ember_cinder_bolt = 3 } })
		T.equal(u.reason, nil, "legal deck")
		T.equal(u.view.deck.glacier_crystal_barrier, nil, "deck replaced")
		T.equal(send({ kind = "Equip", itemId = "apprentice_wand" }).reason, "not owned", "can't equip what you lack")
		T.equal(send({ kind = "Equip", itemId = "apprentice_wand", extra = 1 }).reason, "unexpected field", "shape")
		T.equal(send("hello").reason, "not a table", "junk")
		T.truthy(u.seq < send({ kind = "Refresh" }).seq, "seq rises")
		-- Requests can't pay anything: there is no request that grants XP, currency or items.
		T.equal(w.profiles[1].currency, 0, "no currency from requests")
	end)

	T.test("request floods are dropped without replies", function()
		local w = makeWorld()
		local a = player(1)
		w.profiles[1] = Profile.new(0)
		for _ = 1, ProgressTypes.Limits.RequestLimit + 4 do
			ProgressHub.onRequest(w.progress, a, { kind = "Refresh" })
		end
		T.equal(#updates(w, 1), ProgressTypes.Limits.RequestLimit, "extra requests ignored")
	end)

	T.test("request shapes: deck sizes, ids and numbers are checked before the rules", function()
		local big = {}
		for i = 1, ProgressTypes.Limits.MaxDeckEntries + 1 do
			big[`spell_{i}`] = 1
		end
		local cases: { { any } } = {
			{ { kind = "SetDeck", deck = big }, "deck too big" },
			{ { kind = "SetDeck", deck = { ember_cinder_bolt = 0.5 } }, "bad deck" },
			{ { kind = "SetDeck", deck = { [1] = 3 } }, "bad deck" },
			{ { kind = "SetDeck", deck = "all" }, "bad deck" },
			{ { kind = "ChooseSchool", school = string.rep("x", 41) }, "bad school" },
			{ { kind = "Equip" }, "bad itemId" },
			{ { kind = "GiveMeGold" }, "unknown request" },
		}
		for i, case in cases do
			local request, reason = ProgressTypes.validateRequest(case[1])
			T.equal(request, nil, `case {i} refused`)
			T.equal(reason, case[2], `case {i} reason`)
		end
		local ok = ProgressTypes.validateRequest({ kind = "Unequip", slot = "Wand" })
		T.equal(ok and (ok :: any).slot, "Wand", "valid unequip")
	end)

	T.test("P10i: a full deck of all different spells is accepted (16 cards, 16 spells)", function()
		T.truthy(
			ProgressTypes.Limits.MaxDeckEntries >= ProgressionConfig.Deck.MaxSize,
			"a request can list every spell a full deck can hold"
		)
		local w = makeWorld()
		local data = student("Ember")
		data.level = 10
		w.profiles[1] = data
		local deck = {}
		local count = 0
		for _, id in Profile.unlockedSpells(data) do
			if count < ProgressionConfig.Deck.MaxSize then
				deck[id] = 1
				count += 1
			end
		end
		T.equal(count, ProgressionConfig.Deck.MaxSize, "enough spells unlocked for the test")
		w.now += 1
		ProgressHub.onRequest(w.progress, player(1), { kind = "SetDeck", deck = deck })
		local list = updates(w, 1)
		local u = list[#list]
		T.equal(u.reason, nil, "accepted")
		local saved = 0
		for _ in u.view.deck do
			saved += 1
		end
		T.equal(saved, ProgressionConfig.Deck.MaxSize, "all 16 spells saved")
	end)

	T.test("G28: loading a save sends the view, with the missed level rewards as a reward message", function()
		local w = makeWorld()
		local data = student("Tempest")
		data.level = 10
		w.profiles[1] = data
		ProgressHub.loaded(w.progress, player(1))
		local list = updates(w, 1)
		T.equal(#list, 1, "one update")
		local reward = list[1].reward :: any
		T.equal(reward.items.adept_robe, 1)
		T.equal(reward.items.scholar_hat, 1)
		ProgressHub.loaded(w.progress, player(1))
		T.equal(updates(w, 1)[2].reward, nil, "nothing paid twice on the next join")
		ProgressHub.loaded(w.progress, player(2))
		T.equal(#updates(w, 2), 0, "no profile: nothing sent")
	end)

	T.test("views go only to their owner, and only once the profile is loaded", function()
		local w = makeWorld()
		ProgressHub.sendUpdate(w.progress, player(5), nil, nil)
		T.equal(#w.sent, 0, "nothing before the profile loads")
		w.profiles[5] = student("Ember")
		ProgressHub.sendUpdate(w.progress, player(5), nil, nil)
		T.equal(#w.sent, 1, "one message")
		T.equal(w.sent[1].userId, 5, "to the owner")
		local view = w.sent[1].payload.view
		T.equal(view.quests[1].id, "first_lesson", "first quest offered")
		T.equal(view.quests[1].status, "Available", "available")
		T.equal(#view.unlocked, 3, "three spells unlocked at level 1 for Ember (Flame Serpent is their own)")
		T.equal(CombatTypes.Remotes.Snapshot ~= ProgressTypes.Remotes.Update, true, "distinct remotes")
	end)

	T.test("quests: talk, accept, progress by talking and visiting, turn in once", function()
		local w = makeWorld()
		local a = player(1)
		w.profiles[1] = student("Ember")
		local function last(): ProgressTypes.Update
			local list = updates(w, 1)
			return list[#list]
		end
		local function send(payload: any): ProgressTypes.Update
			w.now += 1
			ProgressHub.onRequest(w.progress, a, payload)
			return last()
		end
		local function talk(npcId: string): ProgressTypes.Update
			w.now += 2
			ProgressHub.talkTo(w.progress, a, npcId)
			return last()
		end

		-- Accepting needs a recent talk with the giver.
		T.equal(send({ kind = "AcceptQuest", questId = "first_lesson" }).reason, "talk to them first", "not talking")
		local u = talk("professor_sorrel")
		T.equal(u.dialogue and u.dialogue.name, "Professor Sorrel", "dialogue sent")
		T.equal(u.dialogue and u.dialogue.entries[1].action, "Offer", "offers the first lesson")
		T.equal(send({ kind = "AcceptQuest", questId = "nope" }).reason, "unknown quest", "unknown quest")
		u = send({ kind = "AcceptQuest", questId = "first_lesson" })
		T.equal(u.reason, nil, "accepted")
		T.equal(u.dialogue and u.dialogue.entries[1].action, "Active", "dialogue refreshed after accepting")
		T.equal(Quests.status(w.profiles[1], "first_lesson"), "Active", "active")

		-- Talking to Quill finishes the step; the reward is paid only at Sorrel.
		talk("archivist_quill")
		T.equal(Quests.status(w.profiles[1], "first_lesson"), "ReadyToTurnIn", "talk step done")
		u = send({ kind = "TurnIn", questId = "first_lesson" })
		T.equal(u.reason, "wrong person", "Quill can't complete Sorrel's quest")
		T.equal(w.profiles[1].currency, 0, "nothing paid yet")
		talk("professor_sorrel")
		u = send({ kind = "TurnIn", questId = "first_lesson" })
		T.equal(u.reason, nil, "turned in")
		T.equal(u.reward and u.reward.currency, 20, "reward sent with the update")
		T.equal(Inventory.count(w.profiles[1], "apprentice_wand"), 1, "item paid")
		T.truthy(send({ kind = "TurnIn", questId = "first_lesson" }).reason, "second turn-in refused")
		T.equal(w.profiles[1].currency, 20, "paid once")

		-- Visiting a zone moves a Visit quest on, once per entry.
		send({ kind = "AcceptQuest", questId = "restless_wood" })
		T.equal(Quests.status(w.profiles[1], "restless_wood"), "Active", "second quest accepted")
		local before = #updates(w, 1)
		ProgressHub.setZone(w.progress, a, "academy_courtyard")
		T.equal(#updates(w, 1), before, "a zone no quest needs sends nothing")
		ProgressHub.setZone(w.progress, a, "hollowmere_wood")
		T.equal(Quests.status(w.profiles[1], "restless_wood"), "ReadyToTurnIn", "visited")
		T.equal(#updates(w, 1), before + 1, "one update for the change")
		ProgressHub.setZone(w.progress, a, "hollowmere_wood")
		T.equal(#updates(w, 1), before + 1, "staying in the zone counts once")
		ProgressHub.setZone(w.progress, a, "made_up_zone")
		T.equal(#updates(w, 1), before + 1, "unknown zones are ignored")
	end)

	T.test("talks go stale, repeat talks are throttled, unknown NPCs are ignored", function()
		local w = makeWorld()
		local a = player(1)
		w.profiles[1] = student("Ember")
		ProgressHub.talkTo(w.progress, a, "made_up_npc")
		T.equal(#updates(w, 1), 0, "unknown NPC ignored")
		ProgressHub.talkTo(w.progress, a, "professor_sorrel")
		ProgressHub.talkTo(w.progress, a, "professor_sorrel")
		T.equal(#updates(w, 1), 1, "double prompt within the cooldown counts once")
		w.now += ProgressHub.DialogueSeconds + 1
		ProgressHub.onRequest(w.progress, a, { kind = "AcceptQuest", questId = "first_lesson" })
		local list = updates(w, 1)
		T.equal(list[#list].reason, "talk to them first", "stale talk")
		T.equal(Quests.status(w.profiles[1], "first_lesson"), "Available", "not accepted")
		-- Talking to the wrong NPC doesn't let you accept someone else's quest.
		ProgressHub.talkTo(w.progress, a, "warden_bramble")
		ProgressHub.onRequest(w.progress, a, { kind = "AcceptQuest", questId = "first_lesson" })
		list = updates(w, 1)
		T.equal(list[#list].reason, "talk to them first", "wrong giver")
		-- No talk or zone state is kept for players without a profile, and leaving clears it.
		ProgressHub.talkTo(w.progress, player(9), "professor_sorrel")
		ProgressHub.setZone(w.progress, player(9), "hollowmere_wood")
		T.equal(#updates(w, 9), 0, "nothing for an unloaded player")
		ProgressHub.forget(w.progress, a)
		T.equal(w.progress.talking[1], nil, "talk forgotten on leave")
		local request = ProgressTypes.validateRequest({ kind = "TurnIn", questId = "first_lesson" })
		T.equal(request and (request :: any).questId, "first_lesson", "valid turn-in shape")
		T.equal(select(2, ProgressTypes.validateRequest({ kind = "AcceptQuest" })), "bad questId", "needs an id")
	end)
end
