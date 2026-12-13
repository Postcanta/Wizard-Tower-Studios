--!strict
-- P10m: the developer panel's server side. Owner: T. Progress shortcuts for testing (XP, Glimmer, quests, the
-- tutorial, a fresh start), for the game's owner only.
--
-- Security: the client only names an action. ProgressHub checks the player's UserId against DevTools.UserIds on
-- every request (DevTools.allowed) and tells only listed players that the panel exists (ProgressView.dev), so
-- anyone else's client can neither see nor use it. Changes go through the usual rules (Rewards, Quests, Profile),
-- so the save stays valid. These change the real save: there is no undo.

local DevActions = require("@game/ReplicatedStorage/Shared/Progression/DevActions")
local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")
local Rewards = require("@game/ReplicatedStorage/Shared/Progression/Rewards")

type ProfileData = Profile.ProfileData

local DevTools = {}

-- Who may use the panel: Fuused (the game's owner, game.CreatorId; looked up in Studio, P10m).
DevTools.UserIds = table.freeze({ [55933890] = true } :: { [number]: boolean })

function DevTools.allowed(userId: number): boolean
	return DevTools.UserIds[userId] == true
end

local function grant(data: ProfileData, reward: QuestConfig.Reward): (boolean, string?, Rewards.Summary?)
	return true, nil, Rewards.grant(data, reward)
end

-- XP from here to the top level (0 at the top).
local function xpToMax(data: ProfileData): number
	local need, level = -data.xp, data.level
	local step = Profile.xpToNext(level)
	while step do
		need += step
		level += 1
		step = Profile.xpToNext(level)
	end
	return math.max(0, need)
end

-- Moves one quest on by one stage: start it, finish its current step, or hand it in (paying its reward).
local function questStep(data: ProfileData, questId: string?): (boolean, string?, Rewards.Summary?)
	local quest = if questId then QuestConfig.get(questId) else nil
	if not (quest and questId) then
		return false, "follow a quest first"
	end
	local status = Quests.status(data, questId)
	if status == "Available" then
		local ok, reason = Quests.accept(data, questId)
		return ok, reason, nil
	elseif status == "Active" then
		local state = data.quests[questId]
		state.step += 1
		state.progress = 0
		return true, nil, nil
	elseif status == "ReadyToTurnIn" then
		local summary, reason = Quests.turnIn(data, questId, quest.turnIn)
		return summary ~= nil, reason, summary
	end
	return false, `quest is {status}`
end

local function dropClaims(data: ProfileData, keep: (key: string) -> boolean)
	for key in table.clone(data.claimed) do
		if not keep(key) then
			data.claimed[key] = nil
		end
	end
end

local function startsWith(key: string, prefix: string): boolean
	return string.sub(key, 1, #prefix) == prefix
end

-- Runs one action on this profile. Returns ok, a reason when not, and a reward summary when something paid out.
-- The caller has already checked DevTools.allowed.
function DevTools.run(
	data: ProfileData,
	action: string,
	questId: string?,
	now: number
): (boolean, string?, Rewards.Summary?)
	if not DevActions.get(action) then
		return false, "unknown dev action"
	end
	if action == "Xp100" then
		return grant(data, { xp = 100 })
	elseif action == "Xp1000" then
		return grant(data, { xp = 1000 })
	elseif action == "MaxLevel" then
		local need = xpToMax(data)
		if need == 0 then
			return false, "already at the top level"
		end
		return grant(data, { xp = need })
	elseif action == "Glimmer500" then
		return grant(data, { currency = 500 })
	elseif action == "Glimmer5000" then
		return grant(data, { currency = 5000 })
	elseif action == "QuestStep" then
		return questStep(data, questId)
	elseif action == "ResetQuests" then
		-- Every quest back to new (their rewards can be earned again).
		data.quests = {}
		dropClaims(data, function(key)
			return not startsWith(key, "quest:")
		end)
	elseif action == "ResetTutorial" then
		-- Tips unseen and the guided first battle offered again; that battle needs no wins on record (GuideConfig).
		dropClaims(data, function(key)
			return key ~= GuideConfig.DoneKey and key ~= GuideConfig.SkippedKey and not startsWith(key, "tip:")
		end)
		data.stats.battlesWon = 0
	elseif action == "ResetSchool" then
		-- The school picker opens again; the deck goes with the school (a new pick deals that school's starter deck).
		data.school = nil
		data.deck = {}
	elseif action == "NewSave" then
		-- A brand-new player's save, keeping only settings (camera, quest arrow).
		local fresh = Profile.new(now) :: any
		local keep = {}
		for key in data.claimed do
			if startsWith(key, "setting:") or startsWith(key, "camera:") then
				keep[key] = true
			end
		end
		for key in table.clone(data :: any) do
			(data :: any)[key] = nil
		end
		for key, value in fresh do
			(data :: any)[key] = value
		end
		data.claimed = keep
	end
	return true, nil, nil
end

return table.freeze(DevTools)
