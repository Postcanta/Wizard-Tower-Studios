--!strict
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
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
		T.equal(me.maxHealth, 760, "700 + 60 from the cloak")
		local cards = #me.deck + #me.hand + #me.discard
		T.equal(cards, 6, "Glacier starter deck: 6 cards, not the 12-card prototype deck")
		for _, list in { me.deck, me.hand } do
			for _, card in list do
				T.truthy(data.deck[card.spellId], `{card.spellId} is in the saved deck`)
			end
		end
		T.equal(CombatRules.boosted(me, 100), 112, "power +12%")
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
		T.equal(#view.unlocked, 2, "two spells unlocked at level 1 for Ember")
		T.equal(CombatTypes.Remotes.Snapshot ~= ProgressTypes.Remotes.Update, true, "distinct remotes")
	end)
end
