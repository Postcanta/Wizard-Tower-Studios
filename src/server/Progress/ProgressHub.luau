--!strict
-- Progress hub (T20). Owner: T. Connects saved profiles to the game: pays battle rewards, moves quests on, turns
-- client requests (pick a school, set a deck, equip, accept and turn in quests) into profile changes, and sends
-- each player their own view. Talking to NPCs and entering zones come from the world (World.luau), not from clients.
-- No Roblox services in here (they are passed in), so it runs in tests; CombatServer.server.luau wires it up.
--
-- Security:
--   * Who is acting comes from the Player object, never from the payload. Payloads are shape-checked
--     (ProgressTypes) and then rule-checked (Profile, Inventory) against the server's copy.
--   * Rewards are only ever paid from server events (a battle the server ran), never from a client request.
--     Each fight pays each player at most once (fight id guard), on top of BattleHub calling once per fight.
--   * A per-player rate limit drops floods first. Views go only to their owner.
--   * Quests can only be accepted or turned in shortly after the server saw the player use that NPC's prompt
--     (the prompt's distance is the proximity check), so a client cannot accept or complete a quest from afar.

local Battle = require("../Combat/Battle")
local DevTools = require("./DevTools")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CameraSetting = require("@game/ReplicatedStorage/Shared/Progression/CameraSetting")
local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local QuestNav = require("@game/ReplicatedStorage/Shared/Progression/QuestNav")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")
local Rewards = require("@game/ReplicatedStorage/Shared/Progression/Rewards")

type ProfileData = Profile.ProfileData
export type PlayerRef = { UserId: number, DisplayName: string }

export type Config = {
	net: { fire: (player: PlayerRef, remote: string, payload: any) -> () },
	-- The player's loaded profile, or nil while it loads (or if it failed to load).
	getProfile: (player: PlayerRef) -> ProfileData?,
	roll: () -> number, -- [0, 1), server RNG, for drops
	clock: () -> number,
	guidePreview: (() -> boolean)?, -- P10c: Studio's guide preview (GuideConfig.PreviewAttribute)
}

export type Hub = {
	config: Config,
	seq: { [number]: number },
	requestTimes: { [number]: { number } },
	paid: { [string]: boolean }, -- "<fightId>:<userId>"
	paidCount: number,
	talking: { [number]: { npc: string, at: number } }, -- last NPC each player talked to, and when
	zone: { [number]: string }, -- the zone each player is in now
}

local ProgressHub = {}

ProgressHub.MaxPaidMemory = 2000 -- fight guards kept; older fights can no longer call back
ProgressHub.DialogueSeconds = 120 -- how long after talking an accept or turn-in still counts
ProgressHub.TalkCooldown = 1 -- repeat talks to the same NPC faster than this are ignored

function ProgressHub.new(config: Config): Hub
	return { config = config, seq = {}, requestTimes = {}, paid = {}, paidCount = 0, talking = {}, zone = {} }
end

-- The owner's view of their profile.
-- What the player starts a battle with: health, round-1 energy and power, from levels and equipment (G26).
local function battleStats(data: ProfileData): ProgressTypes.BattleStats
	local bonuses = Inventory.bonuses(data)
	return {
		health = BattleRules.Player.MaxHealth + ProgressionConfig.levelHealth(data.level) + bonuses.health,
		energy = BattleRules.Energy.Start + ProgressionConfig.levelEnergy(data.level),
		power = bonuses.power,
	}
end

-- `guidePreview`: show the guide as a new player would see it (Studio's preview).
function ProgressHub.view(data: ProfileData, guidePreview: boolean?): ProgressTypes.ProgressView
	local quests = {}
	for _, quest in QuestConfig.Quests do
		local status = Quests.status(data, quest.id)
		if status ~= "Locked" then
			local state = data.quests[quest.id]
			table.insert(quests, {
				id = quest.id,
				status = status,
				step = state and state.step,
				progress = state and state.progress,
			})
		end
	end
	return {
		school = data.school,
		level = data.level,
		xp = data.xp,
		xpToNext = Profile.xpToNext(data.level),
		currency = data.currency,
		deck = table.clone(data.deck),
		unlocked = Profile.unlockedSpells(data),
		inventory = table.clone(data.inventory),
		equipped = table.clone(data.equipped),
		bonuses = Inventory.bonuses(data),
		battleStats = battleStats(data),
		quests = quests,
		stats = table.clone(data.stats),
		guide = if guidePreview
			then { tipsOn = true, seen = {}, done = false }
			else { -- P10c
				tipsOn = GuideConfig.tipsOn(data),
				seen = GuideConfig.seen(data),
				done = data.claimed[GuideConfig.DoneKey] == true,
			},
		camera = CameraSetting.modeOf(data), -- P8e
		questArrow = QuestNav.arrowOn(data.claimed), -- P10l
	}
end

-- P10c: whether this player's next solo fight at GuideConfig.Replaces should be the guided battle (false while their
-- save is loading: they get the usual fight).
function ProgressHub.needsGuide(hub: Hub, player: PlayerRef): boolean
	local data = hub.config.getProfile(player)
	return data ~= nil and (GuideConfig.needsGuide(data) or ProgressHub.guidePreview(hub))
end

-- P10c: Studio's guide preview is on.
function ProgressHub.guidePreview(hub: Hub): boolean
	local preview = hub.config.guidePreview
	return preview ~= nil and preview() == true
end

-- Sends the player their current view (with a reward or a refusal reason if there is one).
function ProgressHub.sendUpdate(
	hub: Hub,
	player: PlayerRef,
	reward: Rewards.Summary?,
	reason: string?,
	dialogue: ProgressTypes.Dialogue?
)
	local data = hub.config.getProfile(player)
	if not data then
		return
	end
	local view = ProgressHub.view(data, ProgressHub.guidePreview(hub))
	if DevTools.allowed(player.UserId) then
		view.dev = true -- P10m: only listed players learn the panel exists
	end
	local seq = (hub.seq[player.UserId] or 0) + 1
	hub.seq[player.UserId] = seq
	hub.config.net.fire(
		player,
		ProgressTypes.Remotes.Update,
		{
			protocolVersion = ProgressTypes.ProtocolVersion,
			seq = seq,
			view = view,
			reward = reward,
			reason = reason,
			dialogue = dialogue,
		} :: ProgressTypes.Update
	)
end

-- A player's save has loaded: pay any level rewards it missed (G28), then send their view.
function ProgressHub.loaded(hub: Hub, player: PlayerRef)
	local data = hub.config.getProfile(player)
	local summary = if data then Rewards.catchUpLevelRewards(data) else nil
	ProgressHub.sendUpdate(hub, player, summary, nil)
end

-- What the player brings into a battle: their deck once they have a school, their equipment bonuses and their
-- level growth (G26).
function ProgressHub.loadout(hub: Hub, player: PlayerRef): Battle.Loadout?
	local data = hub.config.getProfile(player)
	if not data then
		return nil
	end
	local bonuses = Inventory.bonuses(data)
	local deck = if data.school and Profile.validateDeck(data, data.deck) then table.clone(data.deck) else nil
	return {
		deck = deck,
		bonusHealth = bonuses.health + ProgressionConfig.levelHealth(data.level),
		bonusPower = bonuses.power,
		bonusEnergy = ProgressionConfig.levelEnergy(data.level),
		school = data.school, -- P10h: their seal's color in the arena
		finiteDeck = data.level >= ProgressionConfig.FiniteDeck.FromLevel, -- P17 (if finite decks are on)
		wand = data.equipped.Wand, -- P17: Equipment (no combat row: the default wand)
		deckItem = data.equipped.Deck, -- P17: no deck items yet
	}
end

-- A fight the server ran has ended (BattleHub.onFinished). Pays the reward once and moves quests on.
function ProgressHub.battleFinished(hub: Hub, player: PlayerRef, won: boolean, enemyKind: string, fightId: string)
	local key = `{fightId}:{player.UserId}`
	if hub.paid[key] then
		return
	end
	local data = hub.config.getProfile(player)
	if not data then
		return -- profile not loaded: nothing to pay into (and nothing is owed: they could not keep it)
	end
	if hub.paidCount >= ProgressHub.MaxPaidMemory then
		table.clear(hub.paid)
		hub.paidCount = 0
	end
	hub.paid[key] = true
	hub.paidCount += 1
	local summary = Rewards.battleFinished(data, enemyKind, won, hub.config.roll)
	if won and enemyKind == GuideConfig.Encounter then
		data.claimed[GuideConfig.DoneKey] = true -- P10c: the guided battle is done (lost, it is offered again)
	end
	if won then
		Quests.onEvent(data, { kind = "Defeat", enemy = enemyKind })
	end
	ProgressHub.sendUpdate(hub, player, summary, nil)
end

local function limited(hub: Hub, player: PlayerRef): boolean
	local now = hub.config.clock()
	local times = hub.requestTimes[player.UserId]
	if not times then
		times = {}
		hub.requestTimes[player.UserId] = times
	end
	while #times > 0 and now - times[1] >= ProgressTypes.Limits.RequestWindow do
		table.remove(times, 1)
	end
	if #times >= ProgressTypes.Limits.RequestLimit then
		return true
	end
	table.insert(times, now)
	return false
end

local function dialogueFor(data: ProfileData, npcId: string): ProgressTypes.Dialogue?
	local npc = QuestConfig.npc(npcId)
	if not npc then
		return nil
	end
	return { npcId = npcId, name = npc.displayName, greeting = npc.greeting, entries = Quests.forNpc(data, npcId) }
end

-- The NPC this player is talking to, if they used its prompt recently enough.
local function talkingNow(hub: Hub, player: PlayerRef): string?
	local talk = hub.talking[player.UserId]
	if talk and hub.config.clock() - talk.at <= ProgressHub.DialogueSeconds then
		return talk.npc
	end
	return nil
end

-- A Progress_Request from a client. `payload` is never trusted.
function ProgressHub.onRequest(hub: Hub, player: PlayerRef, payload: unknown)
	if limited(hub, player) then
		return
	end
	local request, shapeReason = ProgressTypes.validateRequest(payload)
	if not request then
		ProgressHub.sendUpdate(hub, player, nil, shapeReason)
		return
	end
	local data = hub.config.getProfile(player)
	if not data then
		return
	end
	local ok, reason = true, nil
	local reward: Rewards.Summary? = nil
	local talkingTo: string? = nil
	local r = request :: any
	if r.kind == "ChooseSchool" then
		ok, reason = Profile.chooseSchool(data, r.school)
	elseif r.kind == "SetDeck" then
		ok, reason = Profile.setDeck(data, r.deck)
	elseif r.kind == "Equip" then
		ok, reason = Inventory.equip(data, r.itemId)
	elseif r.kind == "Unequip" then
		ok = Inventory.unequip(data, r.slot)
		reason = if ok then nil else "nothing equipped there"
	elseif r.kind == "SeenTip" then -- P10c
		ok = GuideConfig.markSeen(data, r.tipId)
		reason = if ok then nil else "unknown tip"
	elseif r.kind == "SkipGuide" then -- P10c
		GuideConfig.skip(data)
	elseif r.kind == "SetCamera" then -- P8e
		ok = CameraSetting.set(data, r.mode)
		reason = if ok then nil else "unknown camera setting"
	elseif r.kind == "SetQuestArrow" then -- P10l
		ok = QuestNav.setArrow(data.claimed, r.mode)
		reason = if ok then nil else "unknown arrow setting"
	elseif r.kind == "Dev" then -- P10m: the owner's developer panel; checked here on every request
		if DevTools.allowed(player.UserId) then
			ok, reason, reward = DevTools.run(data, r.action, r.questId, os.time())
		else
			ok, reason = false, "not allowed"
		end
	elseif r.kind == "AcceptQuest" or r.kind == "TurnIn" then
		talkingTo = talkingNow(hub, player)
		local quest = QuestConfig.get(r.questId)
		if not quest then
			ok, reason = false, "unknown quest"
		elseif not talkingTo then
			ok, reason = false, "talk to them first"
		elseif r.kind == "AcceptQuest" then
			if quest.giver ~= talkingTo then
				ok, reason = false, "talk to them first"
			else
				ok, reason = Quests.accept(data, r.questId)
			end
		else
			reward, reason = Quests.turnIn(data, r.questId, talkingTo :: string)
			ok = reward ~= nil
		end
	end
	ProgressHub.sendUpdate(
		hub,
		player,
		reward,
		if ok then nil else reason,
		if talkingTo then dialogueFor(data, talkingTo) else nil
	)
end

-- A player used an NPC's prompt (World.luau). Counts for TalkTo quests and opens that NPC's dialogue.
function ProgressHub.talkTo(hub: Hub, player: PlayerRef, npcId: string)
	if not QuestConfig.npc(npcId) then
		return
	end
	local data = hub.config.getProfile(player)
	if not data then
		return
	end
	local now = hub.config.clock()
	local last = hub.talking[player.UserId]
	if last and last.npc == npcId and now - last.at < ProgressHub.TalkCooldown then
		return
	end
	hub.talking[player.UserId] = { npc = npcId, at = now }
	Quests.onEvent(data, { kind = "TalkTo", npc = npcId })
	ProgressHub.sendUpdate(hub, player, nil, nil, dialogueFor(data, npcId))
end

-- The zone a player's character is in now (nil: none), as World.luau sees it. Entering a zone counts for Visit
-- quests; staying in it does not count again.
function ProgressHub.setZone(hub: Hub, player: PlayerRef, zoneId: string?)
	local data = hub.config.getProfile(player)
	if not data or hub.zone[player.UserId] == zoneId then
		return
	end
	hub.zone[player.UserId] = zoneId
	if zoneId == nil or not table.find(QuestConfig.Zones, zoneId) then
		return
	end
	local changed = Quests.onEvent(data, { kind = "Visit", zone = zoneId })
	if #changed > 0 then
		ProgressHub.sendUpdate(hub, player, nil, nil)
	end
end

-- Player left: forget their per-player counters (the profile itself is saved by PlayerData).
function ProgressHub.forget(hub: Hub, player: PlayerRef)
	hub.seq[player.UserId] = nil
	hub.requestTimes[player.UserId] = nil
	hub.talking[player.UserId] = nil
	hub.zone[player.UserId] = nil
end

return table.freeze(ProgressHub)
