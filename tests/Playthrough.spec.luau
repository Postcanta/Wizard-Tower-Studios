--!strict
-- ALL20: the whole adventure slice played start to finish by one new player, through the real code on both sides.
--   Server: ProgressHub (T20), BattleHub + Battle + CombatRules (T10/G10), Lobby (T11), profile rules (G20).
--   Client: ProgressState (U20) turns every server update into what the screens show, and makes every request.
--   World: positions come from WorldBlueprint (A20). Walking sets the zone the way World.luau does (the character's
--   root inside a zone box), and talking only happens from where the NPC's prompt can be reached.
-- The player fights alone, either with the starter deck all the way or swapping it for a damage deck once level 2
-- unlocks Static Strike. The battle bot sees only what a client sees (its own hand and the public snapshot).

local ArenaBlueprint = require("../src/shared/Art/ArenaBlueprint")
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local EnemyAI = require("@game/ServerScriptService/Server/Gameplay/EnemyAI")
local Lobby = require("@game/ServerScriptService/Server/Combat/Lobby")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressState = require("../src/client/UI/ProgressState")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local WorldBlueprint = require("../src/shared/Art/WorldBlueprint")

type Vec = { x: number, y: number, z: number }

local MaxFightsPerWin = 12 -- a run that needs more than this to win one fight is a failure

-- Park-Miller generator, so the run depends only on the seed.
local function seeded(seed: number): (number, number) -> number
	local state = seed % 2147483646 + 1
	return function(min: number, max: number): number
		state = (state * 48271) % 2147483647
		return min + state % (max - min + 1)
	end
end

local function zoneAt(point: Vec): string?
	for _, zone in WorldBlueprint.Zones do
		local c, s = zone.center, zone.size
		if
			math.abs(point.x - c.x) <= s.x / 2
			and math.abs(point.y - c.y) <= s.y / 2
			and math.abs(point.z - c.z) <= s.z / 2
		then
			return zone.id
		end
	end
	return nil
end

-- Every prompt in the world: NPC talk prompts by NpcId, and the battle start point.
local function prompts(): ({ [string]: { position: Vec, distance: number } }, { position: Vec, distance: number }?)
	local npcs, start = {}, nil
	for _, area in WorldBlueprint.Areas do
		for _, piece in area.pieces do
			local prompt = piece.prompt
			if prompt and prompt.tag == ProgressTypes.World.NpcTag then
				local id = (piece.promptAttributes :: any)[ProgressTypes.World.NpcAttribute]
				npcs[id] = { position = piece.position, distance = prompt.distance }
			elseif prompt and prompt.tag == ArenaBlueprint.StartTag then
				start = { position = piece.position, distance = prompt.distance }
			end
		end
	end
	return npcs, start
end

local function flatDistance(a: Vec, b: Vec): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- A spot a few studs from a prompt, on the zone side (towards the zone's centre), at standing root height.
local function besidePrompt(prompt: { position: Vec, distance: number }): Vec
	local p = prompt.position
	local zone = zoneAt({ x = p.x, y = 3, z = p.z })
	local toward = { x = 0, z = 0 }
	for _, z in WorldBlueprint.Zones do
		if z.id == zone then
			local dx, dz = z.center.x - p.x, z.center.z - p.z
			local length = math.max(math.sqrt(dx * dx + dz * dz), 0.001)
			toward = { x = dx / length, z = dz / length }
		end
	end
	local step = math.min(5, prompt.distance - 1)
	return { x = p.x + toward.x * step, y = 3, z = p.z + toward.z * step }
end

type Run = {
	now: number,
	state: ProgressState.State, -- the client
	data: Profile.ProfileData, -- the server's copy of the save
	progress: ProgressHub.Hub,
	battles: BattleHub.Hub,
	lobby: Lobby.Lobby,
	me: { UserId: number, DisplayName: string },
	at: Vec,
	snapshot: any,
	hand: any,
	fights: number,
	wins: number,
	log: { string },
}

local function newRun(seed: number): Run
	local run: Run = {
		now = 1000,
		state = ProgressState.new(),
		data = Profile.new(0),
		me = { UserId = 55, DisplayName = "Newcomer" },
		at = { x = WorldBlueprint.Spawn.x, y = 3, z = WorldBlueprint.Spawn.z },
		fights = 0,
		wins = 0,
		log = {},
	} :: any
	local rng = seeded(seed)
	local net = {
		fire = function(_, remote: string, payload: any)
			if remote == ProgressTypes.Remotes.Update then
				ProgressState.applyUpdate(run.state, payload, run.now)
			elseif remote == CombatTypes.Remotes.Snapshot then
				run.snapshot = payload
			elseif remote == CombatTypes.Remotes.PrivateHand then
				run.hand = payload
			end
		end,
	}
	run.progress = ProgressHub.new({
		net = net,
		getProfile = function()
			return run.data
		end,
		roll = function(): number
			return rng(0, 999) / 1000
		end,
		clock = function()
			return run.now
		end,
	})
	run.battles = BattleHub.new({
		net = net,
		clock = function()
			return run.now
		end,
		rng = rng,
		makeRules = CombatRules.new,
		enemy = { id = "E1", displayName = "Hollow Sentinel" },
		enemyKind = "hollow_sentinel",
		loadoutFor = function(p)
			return ProgressHub.loadout(run.progress, p)
		end,
		onFinished = function(p, won, enemyKind, fightId)
			ProgressHub.battleFinished(run.progress, p, won, enemyKind, fightId)
		end,
	})
	run.lobby = Lobby.new(function(group)
		BattleHub.startBattle(run.battles, group)
	end)
	return run
end

local function send(run: Run, request: any)
	if request then
		run.now += 1
		ProgressHub.onRequest(run.progress, run.me, request)
	end
end

-- Walk to a point; the server's zone check sees where the character is now.
local function walkTo(run: Run, point: Vec)
	run.now += 5
	run.at = point
	ProgressHub.setZone(run.progress, run.me, zoneAt(point))
end

local function choiceIds(run: Run): string
	local ids = {}
	local view = ProgressState.dialogueView(run.state)
	for _, c in (view and view.choices or {}) :: { any } do
		table.insert(ids, c.id)
	end
	return table.concat(ids, ",")
end

local function tap(run: Run, id: string)
	run.now += 1
	send(run, ProgressState.tapDialogue(run.state, id))
end

-- Pick a quest in the open dialogue and page through its lines to the last choice (accept or turn in).
local function pickQuest(run: Run, questId: string): string
	tap(run, `quest:{questId}`)
	while string.find(choiceIds(run), "next", 1, true) do
		tap(run, "next")
	end
	return choiceIds(run)
end

local function status(run: Run, questId: string): string
	for _, quest in (run.state.view :: any).quests do
		if quest.id == questId then
			return quest.status
		end
	end
	return "Locked"
end

-- The client-side bot: shield when below half health and unshielded, otherwise the hardest hitting card it can play.
local function botRequest(run: Run): any
	local snap, hand = run.snapshot, run.hand
	local mine
	for _, p in snap.participants do
		if p.id == hand.participantId then
			mine = p
		end
	end
	local shielded = false
	for _, s in mine.statuses do
		shielded = shielded or s.kind == "Shield"
	end
	local hurt = mine.health < mine.maxHealth / 2 and not shielded
	local best, bestValue = nil, 0
	for _, card in hand.cards do
		local spell = SpellConfig.ById[card.spellId]
		if card.playable then
			local value = EnemyAI.averageDamage(spell)
			if spell.targeting == "SingleAlly" or spell.targeting == "AllAllies" then
				value = if hurt then math.huge else 0
			end
			if value > bestValue then
				best, bestValue = card, value
			end
		end
	end
	if not best then
		return { kind = "Pass", battleId = snap.battleId, round = snap.round }
	end
	local targeting = SpellConfig.ById[best.spellId].targeting
	local ally = targeting == "SingleAlly" or targeting == "AllAllies"
	return {
		kind = "Cast",
		battleId = snap.battleId,
		round = snap.round,
		cardId = best.cardId,
		targetId = if ally then mine.id else "E1",
	}
end

-- Plays the current fight out from the client's view. Returns whether it was won.
local function playFight(run: Run): boolean
	assert(run.snapshot and run.snapshot.phase == "Planning", "a fight is on")
	local before = { won = run.data.stats.battlesWon, xp = run.data.xp, currency = run.data.currency }
	local guard = 0
	while run.snapshot.phase == "Planning" do
		guard += 1
		assert(guard < 100, "battle ends")
		run.now += 1
		BattleHub.onRequest(run.battles, run.me, botRequest(run))
	end
	local won = run.snapshot.outcome == "Victory"
	run.fights += 1
	run.wins += if won then 1 else 0
	table.insert(run.log, `{if won then "won" else "lost"} in {run.snapshot.round} rounds`)
	assert(run.data.stats.battlesWon == before.won + (if won then 1 else 0), "wins are counted once")
	if not won then
		assert(run.data.xp == before.xp and run.data.currency == before.currency, "a loss pays nothing")
	end
	return won
end

-- Use the Sentinel Stone and fight in the arena until `wins` more fights are won, pressing Rematch after each
-- fight that still leaves wins to get, then Leave: the battle closes for the player at once and ArenaView
-- puts the character back by the stone.
local function fightUntilWins(run: Run, stone: { position: Vec, distance: number }, wins: number)
	assert(flatDistance(run.at, stone.position) <= stone.distance, "standing at the stone")
	local back = run.at
	run.snapshot, run.hand = nil, nil
	Lobby.join(run.lobby, run.me, run.now)
	run.now += Lobby.DefaultWaitSeconds
	Lobby.tick(run.lobby, run.now)
	local o = ArenaBlueprint.Origin
	walkTo(run, { x = o.x, y = o.y + 3, z = o.z }) -- the arena is outside every zone
	local target, fights = run.wins + wins, 0
	while true do
		fights += 1
		assert(fights <= MaxFightsPerWin * wins, `needed more than {MaxFightsPerWin * wins} fights for {wins} wins`)
		playFight(run)
		if run.wins >= target then
			break
		end
		run.now += 2
		BattleHub.onRequest(run.battles, run.me, { kind = "Rematch", battleId = run.snapshot.battleId })
	end
	run.now += 2
	BattleHub.onRequest(run.battles, run.me, { kind = "Leave", battleId = run.snapshot.battleId })
	assert(run.snapshot.phase == "Cleanup", "Leave closes the battle straight away")
	assert(not BattleHub.isBusy(run.battles, run.me), "seat freed after the battle")
	walkTo(run, back)
end

local function playThrough(T, seed: number, school: string, rebuild: boolean)
	local run = newRun(seed)
	local npcs, stone = prompts()
	assert(stone, "the world has a battle start point")
	local function talkTo(npcId: string)
		local npc = npcs[npcId]
		walkTo(run, besidePrompt(npc))
		T.truthy(flatDistance(run.at, npc.position) <= npc.distance, `{npcId} can be reached from where you stand`)
		run.now += 2
		ProgressHub.talkTo(run.progress, run.me, npcId)
		T.equal((ProgressState.dialogueView(run.state) :: any).name, (QuestConfig.npc(npcId) :: any).displayName)
	end
	local function done(questId: string)
		T.equal(Quests.status(run.data, questId), "Complete", `{questId} complete on the server`)
		T.equal(status(run, questId), "Complete", `{questId} complete on the client`)
	end

	-- Join: the picker opens, pick a school.
	ProgressHub.sendUpdate(run.progress, run.me, nil, nil)
	T.truthy(run.state.picker.open, "picker opens for a new player")
	ProgressState.chooseSchoolCard(run.state, school)
	send(run, ProgressState.confirmSchool(run.state))
	T.equal(run.data.school, school, "school saved")
	T.truthy(not run.state.picker.open, "picker closes")
	T.equal(zoneAt(run.at), "academy_courtyard", "spawned in the courtyard")

	-- First Lesson: Sorrel -> Quill in the library -> Sorrel.
	talkTo("professor_sorrel")
	T.equal(pickQuest(run, "first_lesson"), "accept,back", "Sorrel offers the first lesson")
	tap(run, "accept")
	T.equal(ProgressState.tracker(run.state), "First Lesson: Talk to Archivist Quill")
	tap(run, "close")
	talkTo("archivist_quill")
	T.equal(zoneAt(run.at), "academy_library", "Quill is in the library")
	T.equal(status(run, "first_lesson"), "ReadyToTurnIn", "talking to Quill finishes the step")
	tap(run, "close")
	talkTo("professor_sorrel")
	T.equal(pickQuest(run, "first_lesson"), "turnin,back")
	tap(run, "turnin")
	done("first_lesson")
	T.equal(run.data.inventory.apprentice_wand, 1, "got the wand")

	-- Wear the wand (Items tab).
	ProgressState.openSpellbook(run.state, "Items")
	send(run, ProgressState.tapItem(run.state, "apprentice_wand"))
	T.equal(run.data.equipped.Wand, "apprentice_wand", "wand equipped")
	ProgressState.closeSpellbook(run.state)

	-- The Restless Wood: walk out through the gate; entering the wood finishes the step; Bramble completes it.
	T.equal(pickQuest(run, "restless_wood"), "accept,back", "Sorrel offers the next quest")
	tap(run, "accept")
	tap(run, "close")
	walkTo(run, { x = 30, y = 3, z = 0 }) -- the gate, between the courtyard and the wood
	T.equal(status(run, "restless_wood"), "Active", "not there yet")
	talkTo("warden_bramble")
	T.equal(zoneAt(run.at), "hollowmere_wood", "Bramble is in the wood")
	T.equal(status(run, "restless_wood"), "ReadyToTurnIn", "entering the wood counted")
	run.now += 2
	ProgressHub.talkTo(run.progress, run.me, "warden_bramble") -- the visit landed after the talk: talk again
	T.equal(pickQuest(run, "restless_wood"), "turnin,back")
	tap(run, "turnin")
	done("restless_wood")
	T.truthy(run.data.level >= 2, "level 2 after two quests")
	-- Level 2 brings a new spell to every school: Static Strike for Ember and Glacier, Ball Lightning for Tempest (G27).
	T.truthy(ProgressState.hasNewSpells(run.state), "the Spellbook button says when spells are new")
	ProgressState.openSpellbook(run.state, "Items")
	send(run, ProgressState.tapItem(run.state, "novice_hat"))
	T.equal(run.data.equipped.Hat, "novice_hat", "hat equipped")

	-- Level 2: rebuild the deck for damage in the spellbook (Static Strike unlocks for everyone at level 2), or keep
	-- the starter deck all the way (G22: every starter deck can win on its own).
	if rebuild then
		ProgressState.setTab(run.state, "Deck")
		local damage = {
			Ember = { tempest_static_strike = 3, ember_cinder_bolt = 3 },
			Glacier = { glacier_frost_lance = 3, tempest_static_strike = 3, ember_cinder_bolt = 3 },
			Tempest = { tempest_static_strike = 3, ember_cinder_bolt = 3 },
		}
		for spellId, copies in damage[school] do
			for _ = 1, copies do
				ProgressState.changeCopies(run.state, spellId, 1)
			end
		end
		for _ = 1, 3 do
			ProgressState.changeCopies(run.state, "glacier_crystal_barrier", -1)
		end
		send(run, ProgressState.saveDeck(run.state))
		T.equal(run.data.deck.glacier_crystal_barrier, nil, "barriers out")
		T.equal(run.data.deck.tempest_static_strike, 3, "Static Strike in")
	end
	ProgressState.closeSpellbook(run.state)

	-- The Hollow Sentinel: Bramble asks; the Sentinel Stone is a short walk away.
	run.now += 2
	ProgressHub.talkTo(run.progress, run.me, "warden_bramble")
	T.equal(pickQuest(run, "hollow_sentinel"), "accept,back", "Bramble offers the Sentinel")
	tap(run, "accept")
	tap(run, "close")
	walkTo(run, besidePrompt(stone :: any))
	T.equal(zoneAt(run.at), "hollowmere_wood", "the stone is in the wood")
	fightUntilWins(run, stone, 1)
	T.equal(status(run, "hollow_sentinel"), "ReadyToTurnIn", "a win finishes the step")
	T.equal(ProgressState.tracker(run.state), "The Hollow Sentinel: Return to Warden Bramble")
	talkTo("warden_bramble")
	T.equal(pickQuest(run, "hollow_sentinel"), "turnin,back")
	tap(run, "turnin")
	done("hollow_sentinel")
	T.equal(run.data.inventory.warden_cloak, 1, "got the cloak")
	ProgressState.openSpellbook(run.state, "Items")
	send(run, ProgressState.tapItem(run.state, "warden_cloak"))
	T.equal(run.data.equipped.Robe, "warden_cloak", "cloak equipped")
	ProgressState.closeSpellbook(run.state)
	T.truthy(run.data.level >= 3, `level 3 for the last quest (level {run.data.level})`)

	-- Echoes in the Ruins: visiting the ruins too early doesn't count; three more wins, then the ruins, then Bramble.
	T.equal(pickQuest(run, "echoes_in_the_ruins"), "accept,back", "Bramble offers the last quest")
	tap(run, "accept")
	tap(run, "close")
	walkTo(run, { x = 185, y = 3, z = 0 })
	T.equal(zoneAt(run.at), "sunken_ruins", "in the ruins")
	T.equal((run.data.quests.echoes_in_the_ruins :: any).step, 1, "too early: still on the Sentinels")
	walkTo(run, besidePrompt(stone :: any))
	fightUntilWins(run, stone, 3)
	T.equal((run.data.quests.echoes_in_the_ruins :: any).step, 2, "three wins: on to the ruins")
	walkTo(run, { x = 185, y = 3, z = 0 })
	T.equal(status(run, "echoes_in_the_ruins"), "ReadyToTurnIn", "the ruins searched")
	talkTo("warden_bramble")
	T.equal(pickQuest(run, "echoes_in_the_ruins"), "turnin,back")
	tap(run, "turnin")
	done("echoes_in_the_ruins")

	-- The end: everything done, nothing left to track, the boots in the bag, and the screens agree with the save.
	for _, quest in QuestConfig.Quests do
		done(quest.id)
	end
	T.equal(ProgressState.tracker(run.state), nil, "nothing left to track")
	T.equal(run.data.inventory.trail_boots, 1, "got the boots")
	local view = run.state.view :: any
	T.equal(view.level, run.data.level, "client level matches")
	T.equal(view.currency, run.data.currency, "client Glimmer matches")
	T.equal(run.data.stats.battlesWon, run.wins, "every win counted once")
	return run
end

return function(T)
	for _, case in
		{ { school = "Ember", seed = 20 }, { school = "Glacier", seed = 21 }, { school = "Tempest", seed = 22 } }
	do
		for _, rebuild in { true, false } do
			local how = if rebuild then "rebuilding their deck at level 2" else "with the starter deck"
			T.test(`ALL20: a new {case.school} player finishes the adventure alone, {how}`, function()
				local run = playThrough(T, case.seed, case.school, rebuild)
				print(
					`    {case.school} ({how}): level {run.data.level}, {run.data.currency} Glimmer, {run.wins} wins in {run.fights} fights`
				)
			end)
		end
	end
end
