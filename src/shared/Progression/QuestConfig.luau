--!strict
-- Characters, places and quests for the adventure slice (G20). Owner: G. Data only; the rules are in Quests.luau.
-- Ids here are what world objects use (A20/T20): an NPC model's id, a zone's id, an enemy id from BattleRules.

export type Objective =
	{ kind: "TalkTo", npc: string } -- speak to this NPC
	| { kind: "Visit", zone: string } -- walk into this zone
	| { kind: "Defeat", enemy: string, count: number } -- win battles against this enemy

export type Reward = { xp: number?, currency: number?, items: { [string]: number }? }

export type Quest = {
	id: string,
	title: string,
	summary: string,
	giver: string, -- NPC who offers the quest
	turnIn: string, -- NPC who completes it
	level: number, -- level needed to accept
	requires: { string }, -- quests that must be complete first
	steps: { Objective }, -- done in order; the last step is followed by talking to `turnIn`
	reward: Reward,
	dialogue: { offer: { string }, active: { string }, complete: { string } },
}

export type Npc = { id: string, displayName: string, zone: string, greeting: string }

local NPCS: { Npc } = {
	{
		id = "professor_sorrel",
		displayName = "Professor Sorrel",
		zone = "academy_courtyard",
		greeting = "Ah, a new face! Every great wizard started exactly where you're standing.",
	},
	{
		id = "warden_bramble",
		displayName = "Warden Bramble",
		zone = "hollowmere_wood",
		greeting = "Keep to the path. The wood has been restless since the Sentinels woke.",
	},
	{
		id = "archivist_quill",
		displayName = "Archivist Quill",
		zone = "academy_library",
		greeting = "Shh. The books are sleeping. Well, most of them.",
	},
}

local ZONES = { "academy_courtyard", "academy_library", "hollowmere_wood", "sunken_ruins" }

local QUESTS: { Quest } = {
	{
		id = "first_lesson",
		title = "First Lesson",
		summary = "Meet Archivist Quill in the library, then report back to Professor Sorrel.",
		giver = "professor_sorrel",
		turnIn = "professor_sorrel",
		level = 1,
		requires = {},
		steps = { { kind = "TalkTo", npc = "archivist_quill" } },
		reward = { xp = 60, currency = 20, items = { apprentice_wand = 1 } },
		dialogue = {
			offer = {
				"Before any spells, you need to know where the answers live.",
				"Go and introduce yourself to Archivist Quill in the library.",
			},
			active = { "The library is just past the fountain. Quill doesn't bite. Usually." },
			complete = { "Good! Here, every student gets one of these. Try not to set anything on fire." },
		},
	},
	{
		id = "restless_wood",
		title = "The Restless Wood",
		summary = "Find Warden Bramble in Hollowmere Wood.",
		giver = "professor_sorrel",
		turnIn = "warden_bramble",
		level = 1,
		requires = { "first_lesson" },
		steps = { { kind = "Visit", zone = "hollowmere_wood" } },
		reward = { xp = 80, currency = 25, items = { novice_hat = 1 } },
		dialogue = {
			offer = {
				"Something is stirring in Hollowmere Wood. The Warden has asked for help.",
				"Take the gate past the courtyard and find Warden Bramble.",
			},
			active = { "Follow the lanterns out of the courtyard. The Warden will find you." },
			complete = { "You came! Good. Take this hat, it gets cold under the trees." },
		},
	},
	{
		id = "hollow_sentinel",
		title = "The Hollow Sentinel",
		summary = "Defeat a Hollow Sentinel in Hollowmere Wood and return to Warden Bramble.",
		giver = "warden_bramble",
		turnIn = "warden_bramble",
		level = 1,
		requires = { "restless_wood" },
		steps = { { kind = "Defeat", enemy = "hollow_sentinel", count = 1 } },
		reward = { xp = 150, currency = 60, items = { warden_cloak = 1, hollow_shard = 1 } },
		dialogue = {
			offer = {
				"A Hollow Sentinel blocks the old path. Stone and anger, nothing inside.",
				"Break it and the wood will settle. Fill your Spellbook with your hardest spells, and bring a friend.",
			},
			active = { "The Sentinel stands where the path splits. Mind its lightning." },
			complete = { "The wood is quiet again. Wear my cloak, you've earned it." },
		},
	},
	{
		id = "echoes_in_the_ruins",
		title = "Echoes in the Ruins",
		summary = "Defeat three Hollow Sentinels, then search the Sunken Ruins and tell the Warden what you found.",
		giver = "warden_bramble",
		turnIn = "warden_bramble",
		level = 3,
		requires = { "hollow_sentinel" },
		steps = {
			{ kind = "Defeat", enemy = "hollow_sentinel", count = 3 },
			{ kind = "Visit", zone = "sunken_ruins" },
		},
		reward = { xp = 300, currency = 120, items = { trail_boots = 1 } },
		dialogue = {
			offer = {
				"More Sentinels are waking, all walking toward the Sunken Ruins.",
				"Thin them out, then see what is calling them.",
			},
			active = { "The ruins are past the stream. Whatever is down there, don't face it alone." },
			complete = { "Carvings that glow when the Sentinels pass... I'll send word to the academy." },
		},
	},
}

local npcById: { [string]: Npc } = {}
for _, npc in NPCS do
	npcById[npc.id] = table.freeze(npc)
end
local questById: { [string]: Quest } = {}
for _, quest in QUESTS do
	table.freeze(quest.requires)
	for _, step in quest.steps do
		table.freeze(step)
	end
	table.freeze(quest.steps)
	if quest.reward.items then
		table.freeze(quest.reward.items)
	end
	table.freeze(quest.reward)
	for _, lines in quest.dialogue do
		table.freeze(lines)
	end
	table.freeze(quest.dialogue)
	questById[quest.id] = table.freeze(quest)
end

local QuestConfig = {}

QuestConfig.Npcs = table.freeze(NPCS)
QuestConfig.Zones = table.freeze(ZONES)
QuestConfig.Quests = table.freeze(QUESTS)
QuestConfig.MaxActive = 5

function QuestConfig.get(id: string): Quest?
	return questById[id]
end

function QuestConfig.npc(id: string): Npc?
	return npcById[id]
end

return table.freeze(QuestConfig)
