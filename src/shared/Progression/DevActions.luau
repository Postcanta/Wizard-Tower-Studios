--!strict
-- P10m: the developer panel's actions, in the panel's order (labels for the client, ids for the server's
-- DevTools). Knowing this list grants nothing: the server checks who is asking on every request.
-- `confirm`: changes that throw progress away need a second tap.

export type Action = { id: string, label: string, confirm: boolean? }

local DevActions = {}

DevActions.ConfirmSeconds = 3 -- how long a first tap on a confirm action waits for the second

DevActions.List = table.freeze({
	{ id = "Xp100", label = "+100 XP" },
	{ id = "Xp1000", label = "+1000 XP" },
	{ id = "MaxLevel", label = "Max level" },
	{ id = "Glimmer500", label = "+500 Glimmer" },
	{ id = "Glimmer5000", label = "+5000 Glimmer" },
	{ id = "QuestStep", label = "Quest: next step" },
	{ id = "ResetQuests", label = "Reset quests", confirm = true },
	{ id = "ResetTutorial", label = "Replay tutorial", confirm = true },
	{ id = "ResetSchool", label = "Reset school", confirm = true },
	{ id = "NewSave", label = "Start over", confirm = true },
} :: { Action })

local byId: { [string]: Action } = {}
for _, action in DevActions.List do
	byId[action.id] = action
end

function DevActions.get(id: string): Action?
	return byId[id]
end

return table.freeze(DevActions)
