--!strict
-- Progress contracts (T20). Owner: T. Changes need T review and, if breaking, a ProtocolVersion bump.
-- The server owns every profile. Clients send requests (intent only) and get back a full view of their own
-- progress after every change, plus a reward summary when something paid out. Only the owner gets their view.

local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")
local Rewards = require("@game/ReplicatedStorage/Shared/Progression/Rewards")

export type Request =
	{ kind: "ChooseSchool", school: string }
	| { kind: "SetDeck", deck: { [string]: number } }
	| { kind: "Equip", itemId: string }
	| { kind: "Unequip", slot: string }
	| { kind: "AcceptQuest", questId: string } -- only right after talking to the quest's giver
	| { kind: "TurnIn", questId: string } -- only right after talking to the quest's turn-in NPC
	| { kind: "Refresh" } -- ask for the current view again (e.g. after the UI reloads)
	| { kind: "SeenTip", tipId: string } -- P10c: a battle tip was read (GuideConfig)
	| { kind: "SkipGuide" } -- P10c: "Skip tips": no more tips, and no guided battle
	| { kind: "SetCamera", mode: string } -- P8e: the battle camera setting (CameraSetting: Full, Minimal, Off)
	| { kind: "SetQuestArrow", mode: string } -- P10l: the quest navigation arrow (QuestNav.Modes: On, Off)
	| { kind: "Dev", action: string, questId: string? } -- P10m: developer panel (server: DevTools; owner only)

export type QuestView = {
	id: string,
	status: string, -- Quests.Status
	step: number?,
	progress: number?,
}

-- What a player starts a battle with (G26): max health, energy in round 1, and percent power.
export type BattleStats = { health: number, energy: number, power: number }

-- Everything the owner may see about their own progress.
export type ProgressView = {
	school: string?,
	level: number,
	xp: number,
	xpToNext: number?, -- nil at the max level
	currency: number,
	deck: { [string]: number },
	unlocked: { string }, -- spell ids that can go in a deck now
	inventory: { [string]: number },
	equipped: { [string]: string },
	bonuses: { health: number, power: number }, -- equipment only
	battleStats: BattleStats, -- levels and equipment together (G26)
	quests: { QuestView }, -- every quest that isn't Locked
	stats: { battlesWon: number, battlesLost: number },
	-- P10c: onboarding (GuideConfig): whether tips may show, which were seen, and whether the guided battle is done.
	guide: { tipsOn: boolean, seen: { string }, done: boolean },
	camera: string, -- P8e: the battle camera setting (CameraSetting)
	questArrow: boolean, -- P10l: the quest navigation arrow is on (QuestNav)
	dev: boolean?, -- P10m: this player may use the developer panel (DevTools.UserIds); nil for everyone else
}

-- What an NPC says when a player talks to them (sent with the update that follows the talk, an accept or a
-- turn-in). `entries` are Quests.NpcLine: quests this NPC can complete, is tracking, or offers, in that order.
export type Dialogue = {
	npcId: string,
	name: string,
	greeting: string,
	entries: { Quests.NpcLine },
}

export type Update = {
	protocolVersion: number,
	seq: number, -- per player; drop anything older than what you have
	view: ProgressView,
	reward: Rewards.Summary?, -- what was just paid, if anything
	reason: string?, -- why the last request was refused, if it was
	dialogue: Dialogue?, -- set when the player is talking to an NPC
}

local ProgressTypes = {}

ProgressTypes.ProtocolVersion = 1

-- RemoteEvent names, created by the server under ReplicatedStorage.Remotes next to the combat ones.
-- CollectionService tags for world objects (built in Studio by A20). Characters: a ProximityPrompt tagged
-- NpcTag with a string attribute NpcId (a QuestConfig NPC id). Places: BaseParts tagged ZoneTag with a string
-- attribute ZoneId (a QuestConfig zone id); a player is in a zone while their character's root is inside the part's box.
ProgressTypes.World = table.freeze({
	NpcTag = "ArcaneNpc",
	NpcAttribute = "NpcId",
	ZoneTag = "ArcaneZone",
	ZoneAttribute = "ZoneId",
})

ProgressTypes.Remotes = table.freeze({
	Request = "Progress_Request", -- client -> server: Request
	Update = "Progress_Update", -- server -> owner: Update
})

ProgressTypes.Limits = table.freeze({
	MaxIdLength = 40,
	-- Distinct spells in a SetDeck request: as many as a full deck can hold (ProgressionConfig.Deck.MaxSize), since every
	-- spell in it has at least one copy. P10i: was 12, which refused legal decks of 13-16 different spells.
	MaxDeckEntries = 16,
	MaxRequestFields = 4,
	RequestLimit = 6, -- requests per player per RequestWindow seconds
	RequestWindow = 2,
})

local function isId(value: unknown): boolean
	return type(value) == "string" and #value >= 1 and #value <= ProgressTypes.Limits.MaxIdLength
end

local ALLOWED: { [string]: { [string]: boolean } } = {
	ChooseSchool = { kind = true, school = true },
	SetDeck = { kind = true, deck = true },
	Equip = { kind = true, itemId = true },
	Unequip = { kind = true, slot = true },
	AcceptQuest = { kind = true, questId = true },
	TurnIn = { kind = true, questId = true },
	Refresh = { kind = true },
	SeenTip = { kind = true, tipId = true }, -- P10c
	SkipGuide = { kind = true }, -- P10c
	SetCamera = { kind = true, mode = true }, -- P8e
	SetQuestArrow = { kind = true, mode = true }, -- P10l
	Dev = { kind = true, action = true, questId = true }, -- P10m
}

-- Shape check only. Returns a fresh copy, or nil and a reason. Game rules are checked by the server afterwards.
function ProgressTypes.validateRequest(payload: unknown): (Request?, string?)
	if type(payload) ~= "table" then
		return nil, "not a table"
	end
	local fields = payload :: { [unknown]: unknown }
	local kind = fields.kind
	local allowed = type(kind) == "string" and ALLOWED[kind]
	if not allowed then
		return nil, "unknown request"
	end
	local count = 0
	for key in fields do
		count += 1
		if type(key) ~= "string" or not allowed[key] or count > ProgressTypes.Limits.MaxRequestFields then
			return nil, "unexpected field"
		end
	end
	if kind == "Refresh" then
		return { kind = "Refresh" }, nil
	end
	if kind == "SkipGuide" then
		return { kind = "SkipGuide" }, nil
	end
	if kind == "Dev" then -- P10m: who may run it is the server's check (DevTools.allowed)
		if not isId(fields.action) or (fields.questId ~= nil and not isId(fields.questId)) then
			return nil, "bad dev action"
		end
		return { kind = "Dev", action = fields.action :: string, questId = fields.questId :: string? }, nil
	end
	local single = if kind == "ChooseSchool"
		then "school"
		elseif kind == "Equip" then "itemId"
		elseif kind == "Unequip" then "slot"
		elseif kind == "AcceptQuest" or kind == "TurnIn" then "questId"
		elseif kind == "SeenTip" then "tipId"
		elseif kind == "SetCamera" or kind == "SetQuestArrow" then "mode"
		else nil
	if single then
		local value = fields[single]
		if not isId(value) then
			return nil, `bad {single}`
		end
		return ({ kind = kind, [single] = value } :: any) :: Request, nil
	end
	-- SetDeck: a small map of spell id -> whole number.
	if type(fields.deck) ~= "table" then
		return nil, "bad deck"
	end
	local deck: { [string]: number } = {}
	local entries = 0
	for id, copies in fields.deck :: { [unknown]: unknown } do
		entries += 1
		if entries > ProgressTypes.Limits.MaxDeckEntries then
			return nil, "deck too big"
		end
		if not isId(id) or type(copies) ~= "number" or copies ~= copies or copies ~= math.floor(copies) then
			return nil, "bad deck"
		end
		if copies < 0 or copies > 99 then
			return nil, "bad deck"
		end
		deck[id :: string] = copies :: number
	end
	return { kind = "SetDeck", deck = deck }, nil
end

return table.freeze(ProgressTypes)
