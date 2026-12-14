--!strict
-- P10m: the developer panel: only the owner can see or use it, and each action does what its button says.
local DevActions = require("@game/ReplicatedStorage/Shared/Progression/DevActions")
local DevTools = require("@game/ServerScriptService/Server/Progress/DevTools")
local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressState = require("../src/client/UI/ProgressState")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local QuestNav = require("@game/ReplicatedStorage/Shared/Progression/QuestNav")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")

local OWNER = { UserId = 55933890, DisplayName = "Fuused" }
local OTHER = { UserId = 1, DisplayName = "Someone" }

local function setup(data: Profile.ProfileData): (any, { any })
	local sent = {}
	local t = 0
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
			t += 10 -- well apart, so the rate limit never drops a request here
			return t
		end,
	} :: any)
	return hub, sent
end

local function stateFor(view: any): any
	local s = ProgressState.new()
	ProgressState.applyUpdate(s, { protocolVersion = 1, seq = 1, view = view }, 0)
	return s
end

local function ember(): Profile.ProfileData
	local data = Profile.new(0)
	Profile.chooseSchool(data, "Ember")
	return data
end

-- A save as text, keys sorted, to compare before and after.
local function dump(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local keys = {}
	for k in value do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = {}
	for _, k in keys do
		table.insert(parts, `{tostring(k)}={dump(value[k])}`)
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

-- A save partway through the game: a school, a quest under way, a few claims and wins.
local function busy(): Profile.ProfileData
	local data = ember()
	Quests.accept(data, "first_lesson")
	data.claimed[GuideConfig.DoneKey] = true
	data.claimed[GuideConfig.tipKey("hand")] = true
	data.claimed["camera:Classic"] = true
	data.stats.battlesWon = 3
	return data
end

return function(T)
	T.test("P10m: only the owner is told about the panel, and only the owner's requests run", function()
		T.truthy(DevTools.allowed(OWNER.UserId))
		T.truthy(not DevTools.allowed(OTHER.UserId))
		local data = ember()
		local hub, sent = setup(data)
		ProgressHub.loaded(hub, OTHER)
		T.equal(sent[#sent].view.dev, nil, "nobody else's view mentions the panel")
		ProgressHub.onRequest(hub, OTHER, { kind = "Dev", action = "Xp1000" })
		T.equal(data.level, 1, "someone else's request changes nothing")
		T.equal(data.xp, 0)
		T.equal(sent[#sent].reason, "not allowed")
		T.truthy(not ProgressState.isDev(stateFor(sent[#sent].view)), "and their screen shows no Dev button")

		ProgressHub.loaded(hub, OWNER)
		T.equal(sent[#sent].view.dev, true, "the owner's view does")
		ProgressHub.onRequest(hub, OWNER, { kind = "Dev", action = "Xp1000" })
		T.truthy(data.level > 1, `the owner's runs (level {data.level})`)
		T.truthy(sent[#sent].reward and sent[#sent].reward.xp == 1000, "with the usual reward summary")
		ProgressHub.onRequest(hub, OWNER, { kind = "Dev", action = "Hack" })
		T.equal(sent[#sent].reason, "unknown dev action")
	end)

	T.test("P10m: dev requests are shape-checked like every other", function()
		T.truthy(ProgressTypes.validateRequest({ kind = "Dev", action = "Xp100" }))
		T.truthy(ProgressTypes.validateRequest({ kind = "Dev", action = "QuestStep", questId = "first_lesson" }))
		T.equal(ProgressTypes.validateRequest({ kind = "Dev", action = "Xp100", amount = 9e9 }), nil, "no extra fields")
		T.equal(ProgressTypes.validateRequest({ kind = "Dev", action = 5 }), nil)
		T.equal(ProgressTypes.validateRequest({ kind = "Dev", action = "QuestStep", questId = {} }), nil)
	end)

	T.test("P10m: XP, max level and Glimmer go through the usual rewards", function()
		local data = ember()
		local need = Profile.xpToNext(1) :: number
		T.truthy(DevTools.run(data, "Xp100", nil, 0))
		T.truthy(if need > 100 then data.xp == 100 else data.level == 2, "100 XP added")
		local ok, _, summary = DevTools.run(data, "MaxLevel", nil, 0)
		T.truthy(ok and summary)
		T.equal(data.level, ProgressionConfig.MaxLevel)
		T.equal(data.xp, 0)
		T.truthy(not (DevTools.run(data, "MaxLevel", nil, 0)), "nothing past the top")
		local before = data.currency
		DevTools.run(data, "Glimmer5000", nil, 0)
		T.equal(data.currency, before + 5000)
	end)

	T.test("P10m: Quest: next step starts, finishes and hands in the followed quest", function()
		local data = ember()
		local function stepOn(): boolean
			local view = ProgressHub.view(data)
			view.dev = true
			local s = stateFor(view)
			local request = ProgressState.devPress(s, "QuestStep", 0) :: any
			return (DevTools.run(data, request.action, request.questId, 0))
		end
		T.equal(Quests.status(data, "first_lesson"), "Available")
		T.truthy(stepOn())
		T.equal(Quests.status(data, "first_lesson"), "Active", "started")
		T.truthy(stepOn())
		T.equal(Quests.status(data, "first_lesson"), "ReadyToTurnIn", "its one step done")
		local xp = data.xp
		T.truthy(stepOn())
		T.equal(Quests.status(data, "first_lesson"), "Complete", "handed in")
		T.truthy(data.xp ~= xp or data.level > 1, "with its reward")
		T.truthy(not (DevTools.run(data, "QuestStep", nil, 0)), "needs a quest")
	end)

	T.test("P10m: resets: quests, tutorial, school and a fresh start", function()
		local data = ember()
		Quests.accept(data, "first_lesson")
		data.claimed["quest:old"] = true
		data.claimed[GuideConfig.DoneKey] = true
		data.claimed[GuideConfig.tipKey("hand")] = true
		data.claimed[QuestNav.OffKey] = true
		data.stats.battlesWon = 4
		DevTools.run(data, "ResetQuests", nil, 0)
		T.equal(next(data.quests), nil)
		T.equal(data.claimed["quest:old"], nil)
		T.truthy(data.claimed[GuideConfig.DoneKey], "other keys stay")
		DevTools.run(data, "ResetTutorial", nil, 0)
		T.truthy(GuideConfig.needsGuide(data :: any), "the guided battle comes back")
		T.equal(data.claimed[GuideConfig.tipKey("hand")], nil, "tips unseen")
		DevTools.run(data, "ResetSchool", nil, 0)
		T.equal(data.school, nil)
		T.equal(next(data.deck), nil)
		DevTools.run(data, "Xp1000", nil, 0)
		DevTools.run(data, "NewSave", nil, 77)
		local fresh = Profile.new(77)
		T.equal(data.level, 1)
		T.equal(data.currency, fresh.currency)
		T.equal(data.createdAt, 77)
		T.truthy(data.claimed[QuestNav.OffKey], "settings kept")
		T.truthy(Profile.migrate(data, 0), "still a valid save")
	end)

	T.test("P10m: actions that throw progress away need a second tap", function()
		local data = ember()
		local s = stateFor(ProgressHub.view(data))
		T.truthy(not ProgressState.isDev(s), "no panel without the server's say-so")
		T.equal(ProgressState.devPress(s, "Xp100", 0), nil)
		local view = ProgressHub.view(data)
		view.dev = true
		s = stateFor(view)
		T.truthy(ProgressState.devPress(s, "Xp100", 0), "safe actions send at once")
		for _, action in DevActions.List do
			if action.confirm then
				T.equal(ProgressState.devPress(s, action.id, 10), nil, `{action.id}: first tap arms`)
				T.truthy(string.find(ProgressState.devLabel(s, action.id), "Tap again", 1, true))
				T.truthy(ProgressState.devPress(s, action.id, 11), `{action.id}: second tap sends`)
			end
		end
		ProgressState.devPress(s, "NewSave", 20)
		ProgressState.expireDevArm(s, 20 + DevActions.ConfirmSeconds + 1)
		T.equal(ProgressState.devPress(s, "NewSave", 30), nil, "too slow: arms again instead of sending")
	end)

	T.test("P10m: no request from anyone else changes their save, however it is shaped", function()
		local data = busy()
		local before = dump(data)
		local hub, sent = setup(data)
		local payloads: { any } = {}
		for _, action in DevActions.List do
			table.insert(payloads, { kind = "Dev", action = action.id })
			table.insert(payloads, { kind = "Dev", action = action.id, questId = "first_lesson" })
		end
		for _, odd in { "", "xp100", "XP100", string.rep("a", 65), "Hack" } do
			table.insert(payloads, { kind = "Dev", action = odd })
		end
		table.insert(payloads, { kind = "Dev" })
		table.insert(payloads, { kind = "Dev", action = "MaxLevel", userId = OWNER.UserId })
		table.insert(payloads, { kind = "dev", action = "MaxLevel" })
		table.insert(payloads, "Dev")
		table.insert(payloads, 42)
		for _, payload in payloads do
			ProgressHub.onRequest(hub, OTHER, payload)
		end
		T.equal(dump(data), before, "their save is exactly as it was")
		for _, update in sent do
			T.equal(update.view.dev, nil, "and no update ever offers them the panel")
			T.equal(update.reward, nil, "or pays them anything")
		end
	end)

	T.test("P10m: every action, pressed twice over, leaves a save that loads", function()
		for _, action in DevActions.List do
			local data = busy()
			for _ = 1, 2 do
				DevTools.run(data, action.id, "first_lesson", 50)
			end
			local loaded, reason = Profile.migrate(data, 60)
			T.truthy(loaded, `{action.id}: {tostring(reason)}`)
			T.truthy(data.level >= 1 and data.xp >= 0 and data.currency >= 0, `{action.id}: numbers in range`)
		end
	end)

	T.test("P10m: Quest: next step refuses a quest that is missing, unknown or already done", function()
		local data = busy()
		T.equal(select(2, DevTools.run(data, "QuestStep", nil, 0)), "follow a quest first")
		T.equal(select(2, DevTools.run(data, "QuestStep", "no_such_quest", 0)), "follow a quest first")
		for _ = 1, 3 do
			DevTools.run(data, "QuestStep", "first_lesson", 0)
		end
		T.equal(Quests.status(data, "first_lesson"), "Complete")
		local ok = DevTools.run(data, "QuestStep", "first_lesson", 0)
		T.equal(ok, false, "a finished quest stays finished")
	end)
end
