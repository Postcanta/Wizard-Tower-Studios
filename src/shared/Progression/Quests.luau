--!strict
-- Quest rules (G20). Owner: G. Works on a ProfileData. The server feeds it what happened (talked to an NPC,
-- entered a zone, won a battle) and pays rewards through it; menus and NPC dialogue read the same state.
-- Content: QuestConfig.

local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local Rewards = require("@game/ReplicatedStorage/Shared/Progression/Rewards")

type ProfileData = Profile.ProfileData
type Quest = QuestConfig.Quest

export type Status = "Locked" | "Available" | "Active" | "ReadyToTurnIn" | "Complete"

-- Something that happened in the world.
export type Event =
	{ kind: "TalkTo", npc: string }
	| { kind: "Visit", zone: string }
	| { kind: "Defeat", enemy: string }

-- What an NPC has to say to this player: one entry per quest they offer, are tracking, or can complete.
export type NpcLine = { questId: string, action: "Offer" | "Active" | "TurnIn", lines: { string } }

local Quests = {}

local function claimId(questId: string): string
	return `quest:{questId}`
end

function Quests.isComplete(data: ProfileData, questId: string): boolean
	return data.claimed[claimId(questId)] == true
end

function Quests.status(data: ProfileData, questId: string): Status
	local quest = QuestConfig.get(questId)
	if not quest then
		return "Locked"
	end
	if Quests.isComplete(data, questId) then
		return "Complete"
	end
	local state = data.quests[questId]
	if state then
		return if state.step > #quest.steps then "ReadyToTurnIn" else "Active"
	end
	if data.school == nil or data.level < quest.level then
		return "Locked"
	end
	for _, required in quest.requires do
		if not Quests.isComplete(data, required) then
			return "Locked"
		end
	end
	return "Available"
end

local function activeCount(data: ProfileData): number
	local n = 0
	for _ in data.quests do
		n += 1
	end
	return n
end

function Quests.accept(data: ProfileData, questId: string): (boolean, string?)
	local status = Quests.status(data, questId)
	if status ~= "Available" then
		return false, `quest is {status}`
	end
	if activeCount(data) >= QuestConfig.MaxActive then
		return false, "too many active quests"
	end
	data.quests[questId] = { step = 1, progress = 0 }
	return true, nil
end

local function matches(objective: QuestConfig.Objective, event: Event): boolean
	local o = objective :: any
	local e = event :: any
	if o.kind ~= e.kind then
		return false
	end
	if o.kind == "TalkTo" then
		return o.npc == e.npc
	elseif o.kind == "Visit" then
		return o.zone == e.zone
	else
		return o.enemy == e.enemy
	end
end

-- Moves active quests forward for something that happened. Returns the ids of quests that changed.
function Quests.onEvent(data: ProfileData, event: Event): { string }
	local changed = {}
	for questId, state in data.quests do
		local quest = QuestConfig.get(questId)
		local objective = quest and quest.steps[state.step]
		if objective and matches(objective, event) then
			state.progress += 1
			local needed = if objective.kind == "Defeat" then (objective :: any).count else 1
			if state.progress >= needed then
				state.step += 1
				state.progress = 0
			end
			table.insert(changed, questId)
		end
	end
	table.sort(changed)
	return changed
end

-- Completes a quest at its turn-in NPC and pays the reward, once. Returns the reward summary, or nil and why not.
function Quests.turnIn(data: ProfileData, questId: string, npcId: string): (Rewards.Summary?, string?)
	local quest = QuestConfig.get(questId)
	if not quest then
		return nil, "unknown quest"
	end
	if Quests.status(data, questId) ~= "ReadyToTurnIn" then
		return nil, "quest is not finished"
	end
	if npcId ~= quest.turnIn then
		return nil, "wrong person"
	end
	data.quests[questId] = nil
	local summary = Rewards.grantOnce(data, claimId(questId), quest.reward)
	if not summary then
		return nil, "already completed"
	end
	return summary, nil
end

-- What this NPC says to this player right now, in QuestConfig order: completions first, then active, then offers.
function Quests.forNpc(data: ProfileData, npcId: string): { NpcLine }
	local turnIns, active, offers = {}, {}, {}
	for _, quest in QuestConfig.Quests do
		local status = Quests.status(data, quest.id)
		if status == "ReadyToTurnIn" and quest.turnIn == npcId then
			table.insert(turnIns, { questId = quest.id, action = "TurnIn", lines = quest.dialogue.complete })
		elseif (status == "Active" or status == "ReadyToTurnIn") and quest.giver == npcId then
			table.insert(active, { questId = quest.id, action = "Active", lines = quest.dialogue.active })
		elseif status == "Available" and quest.giver == npcId then
			table.insert(offers, { questId = quest.id, action = "Offer", lines = quest.dialogue.offer })
		end
	end
	local all: { NpcLine } = {}
	for _, list in { turnIns, active, offers } do
		for _, line in list do
			table.insert(all, line :: NpcLine)
		end
	end
	return all
end

return table.freeze(Quests)
