--!strict
-- What the progress screens show and what each tap does (U20). Owner: U. Pure: no Instances, so it runs in tests.
-- Holds the latest view from the server (ProgressTypes.Update), the reward and quest messages to show, the
-- player's unsaved spellbook edits, the NPC dialogue they are in, and the quest log (U20 part 2).
-- Taps return the request to send (or nil). The server re-checks everything.

local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local ItemConfig = require("@game/ReplicatedStorage/Shared/Progression/ItemConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local QuestConfig = require("@game/ReplicatedStorage/Shared/Progression/QuestConfig")
local DevActions = require("@game/ReplicatedStorage/Shared/Progression/DevActions")
local QuestNav = require("@game/ReplicatedStorage/Shared/Progression/QuestNav")
local Quests = require("@game/ReplicatedStorage/Shared/Progression/Quests")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")

type View = ProgressTypes.ProgressView
type Request = ProgressTypes.Request

export type Toast = { lines: { string }, until_: number, kind: "Reward" | "LevelUp" | "Problem" | "Quest" }

export type State = {
	view: View?,
	seq: number,
	version: number, -- bumps on every change, so the screens redraw only when needed
	toasts: { Toast },
	-- sentAt: P10j. hover, confirming, exploring: P10k (a school pointed at, the "are you sure" step, its spell list)
	picker: {
		open: boolean,
		choice: string?,
		dismissed: boolean,
		sentAt: number?,
		hover: string?,
		confirming: boolean,
		exploring: boolean,
	},
	spellbook: { open: boolean, tab: "Deck" | "Items" | "Reactions", draft: { [string]: number } },
	-- Talking to an NPC: what they said (from the server), the quest picked from their list, and the page of its lines.
	dialogue: { open: boolean, data: ProgressTypes.Dialogue?, questId: string?, page: number },
	questLog: { open: boolean },
	-- Spells unlocked since the player last looked at their deck: marked "New" until they close the Deck tab (U21).
	newSpells: { [string]: boolean },
	tracking: string?, -- P10l: the quest the player chose to follow (QuestNav.pick falls back to the first)
	-- P10m: the developer panel (owner only: ProgressView.dev): open, and the confirm action waiting for its second tap.
	dev: { open: boolean, armed: string?, armedUntil: number },
}

export type DialogueChoice = { id: string, label: string, primary: boolean }
export type DialogueView = { name: string, text: string, choices: { DialogueChoice } }

export type QuestRow = {
	id: string,
	title: string,
	status: string, -- Quests.Status
	statusText: string,
	objective: string,
	summary: string,
}

export type SpellRow = {
	spellId: string,
	name: string,
	school: string,
	cost: number,
	copies: number,
	unlocked: boolean,
	lockText: string?, -- "Level 3" when locked
	canAdd: boolean,
	canRemove: boolean,
	isNew: boolean, -- unlocked since the player last looked at their deck
}

export type ItemRow = {
	itemId: string,
	name: string,
	detail: string, -- slot and stats, e.g. "Robe · +60 health"
	count: number,
	equipped: boolean,
	canEquip: boolean,
	reason: string?, -- why it can't be equipped
}

local ProgressState = {}

ProgressState.ToastSeconds = 4

-- One line per school for the picker (SchoolConfig, P4).
local blurbs: { [string]: string } = {}
for _, school in SchoolConfig.All do
	blurbs[school.id] = school.description
end
ProgressState.SchoolBlurbs = table.freeze(blurbs)

function ProgressState.new(): State
	return {
		view = nil,
		seq = 0,
		version = 0,
		toasts = {},
		picker = { open = false, choice = nil, dismissed = false, confirming = false, exploring = false },
		spellbook = { open = false, tab = "Deck", draft = {} },
		dialogue = { open = false, data = nil, questId = nil, page = 1 },
		questLog = { open = false },
		newSpells = {},
		tracking = nil,
		dev = { open = false, armed = nil, armedUntil = 0 },
	}
end

local function changed(state: State)
	state.version += 1
end

-- A profile-shaped table built from the view, so the shared rules (Profile, Inventory) can answer "is this allowed".
local function asProfile(view: View): Profile.ProfileData
	local data = Profile.new(0)
	data.school = view.school :: any
	data.level = view.level
	data.deck = view.deck
	data.inventory = view.inventory
	data.equipped = view.equipped
	return data
end

local function itemName(itemId: string): string
	local item = ItemConfig.get(itemId)
	return if item then item.displayName else itemId
end

-- "+45 XP  ·  +12 Glimmer  ·  Hollow Shard"
function ProgressState.rewardLine(reward: any): string?
	local parts = {}
	if reward.xp and reward.xp > 0 then
		table.insert(parts, `+{reward.xp} XP`)
	end
	if reward.currency and reward.currency > 0 then
		table.insert(parts, `+{reward.currency} {ProgressionConfig.Currency.Name}`)
	end
	local items = {}
	for itemId, count in reward.items or {} do
		table.insert(items, if count > 1 then `{itemName(itemId)} x{count}` else itemName(itemId))
	end
	table.sort(items)
	for _, text in items do
		table.insert(parts, text)
	end
	return if #parts > 0 then table.concat(parts, "  ·  ") else nil
end

-- Quests ---------------------------------------------------------------------------------------------------------

-- "hollowmere_wood" -> "Hollowmere Wood" (zones have ids only).
local function titleCase(id: string): string
	return (
		string.gsub(string.gsub(id, "_", " "), "(%a)([%w]*)", function(first: string, rest: string)
			return string.upper(first) .. rest
		end)
	)
end

local function npcName(npcId: string): string
	local npc = QuestConfig.npc(npcId)
	return if npc then npc.displayName else titleCase(npcId)
end

local function enemyName(enemyId: string): string
	local encounter = BattleRules.Encounters[enemyId]
	return if encounter then encounter.DisplayName else titleCase(enemyId)
end

local STATUS_TEXT = table.freeze({
	ReadyToTurnIn = "Ready to hand in",
	Active = "Under way",
	Available = "New",
	Complete = "Done",
})

local STATUS_ORDER = table.freeze({ ReadyToTurnIn = 1, Active = 2, Available = 3, Complete = 4 })

-- What to do next for a quest, in a few words.
function ProgressState.objectiveText(quest: ProgressTypes.QuestView): string
	local config = QuestConfig.get(quest.id)
	if not config then
		return ""
	end
	if quest.status == "Available" then
		return `Talk to {npcName(config.giver)} to start`
	elseif quest.status == "ReadyToTurnIn" then
		return `Return to {npcName(config.turnIn)}`
	elseif quest.status == "Complete" then
		return "Done"
	end
	local step = config.steps[quest.step or 1] :: any
	if not step then
		return `Return to {npcName(config.turnIn)}`
	elseif step.kind == "TalkTo" then
		return `Talk to {npcName(step.npc)}`
	elseif step.kind == "Visit" then
		return `Go to {titleCase(step.zone)}`
	else
		return `Defeat {enemyName(step.enemy)} ({quest.progress or 0}/{step.count})`
	end
end

-- The quest log: hand-ins first, then quests under way, new ones, and finished ones.
function ProgressState.questRows(state: State): { QuestRow }
	local rows: { QuestRow } = {}
	local view = state.view
	if not view then
		return rows
	end
	for _, quest in view.quests do
		local config = QuestConfig.get(quest.id)
		if config then
			table.insert(rows, {
				id = quest.id,
				title = config.title,
				status = quest.status,
				statusText = (STATUS_TEXT :: any)[quest.status] or quest.status,
				objective = ProgressState.objectiveText(quest),
				summary = config.summary,
			})
		end
	end
	table.sort(rows, function(a, b)
		local oa, ob = (STATUS_ORDER :: any)[a.status] or 9, (STATUS_ORDER :: any)[b.status] or 9
		return if oa == ob then a.id < b.id else oa < ob
	end)
	return rows
end

-- P10l: the quests the arrow can lead to, in tracker order (hand-ins, under way, to start).
function ProgressState.navEntries(state: State): { QuestNav.Entry }
	return if state.view then QuestNav.entries(state.view.quests) else {}
end

-- P10l: the followed quest: the chosen one while it still leads somewhere, else the first.
function ProgressState.tracked(state: State): QuestNav.Entry?
	return QuestNav.pick(ProgressState.navEntries(state), state.tracking)
end

-- P10l: follow this quest (the quest log's Track button).
function ProgressState.track(state: State, questId: string)
	state.tracking = questId
	changed(state)
end

-- P10l: follow the next quest (a click on the tracker).
function ProgressState.trackNext(state: State)
	state.tracking = QuestNav.nextAfter(ProgressState.navEntries(state), state.tracking)
	changed(state)
end

-- P10l: whether the quest arrow is on (the server's setting; on until the view says otherwise).
function ProgressState.questArrowOn(state: State): boolean
	return not (state.view and state.view.questArrow == false)
end

-- P10l: the request that flips the arrow setting.
function ProgressState.toggleQuestArrow(state: State): ProgressTypes.Request
	return { kind = "SetQuestArrow", mode = if ProgressState.questArrowOn(state) then "Off" else "On" }
end

-- One line under the badge for the followed quest, or nil. P10l: quests to start count too (a new player's first
-- quest shows here before they have talked to anyone), and "(1/2)" says there is another to switch to.
function ProgressState.tracker(state: State): string?
	local entries = ProgressState.navEntries(state)
	local entry = QuestNav.pick(entries, state.tracking)
	if not entry or not state.view then
		return nil
	end
	for _, quest in state.view.quests do
		if quest.id == entry.questId then
			local count = if #entries > 1 then `  ({table.find(entries, entry)}/{#entries})` else ""
			return `{entry.title}: {ProgressState.objectiveText(quest)}{count}`
		end
	end
	return nil
end

function ProgressState.openQuestLog(state: State)
	if state.view then
		state.questLog.open = true
		state.spellbook.open = false
		changed(state)
	end
end

function ProgressState.closeQuestLog(state: State)
	state.questLog.open = false
	changed(state)
end

-- Messages for quest changes between two views (none on the first view).
local function questToasts(state: State, old: View?, new: View, now: number)
	if not old then
		return
	end
	local before: { [string]: ProgressTypes.QuestView } = {}
	for _, quest in old.quests do
		before[quest.id] = quest
	end
	for _, quest in new.quests do
		local was = before[quest.id]
		local config = QuestConfig.get(quest.id)
		if was and config then
			local line: string? = nil
			if quest.status ~= was.status then
				if quest.status == "Active" then
					line = "Quest accepted"
				elseif quest.status == "ReadyToTurnIn" then
					line = ProgressState.objectiveText(quest)
				elseif quest.status == "Complete" then
					line = "Quest complete!"
				end
			elseif quest.status == "Active" and (quest.step ~= was.step or quest.progress ~= was.progress) then
				line = ProgressState.objectiveText(quest)
			end
			if line then
				table.insert(state.toasts, {
					lines = { config.title, line },
					until_ = now + ProgressState.ToastSeconds,
					kind = "Quest",
				})
			end
		end
	end
end

-- Dialogue -------------------------------------------------------------------------------------------------------

local function dialogueEntry(state: State): Quests.NpcLine?
	local d = state.dialogue
	if not (d.data and d.questId) then
		return nil
	end
	for _, entry in d.data.entries do
		if entry.questId == d.questId then
			return entry
		end
	end
	return nil
end

-- What the dialogue panel shows: who is talking, what they say, and the buttons.
function ProgressState.dialogueView(state: State): DialogueView?
	local d = state.dialogue
	local data = d.data
	if not (d.open and data) then
		return nil
	end
	local entry = dialogueEntry(state)
	if not entry then
		local choices: { DialogueChoice } = {}
		for _, e in data.entries do
			local config = QuestConfig.get(e.questId)
			local title = if config then config.title else e.questId
			local label = if e.action == "TurnIn"
				then `{title} (done!)`
				elseif e.action == "Active" then `{title} (under way)`
				else title
			table.insert(choices, { id = `quest:{e.questId}`, label = label, primary = e.action ~= "Active" })
		end
		table.insert(choices, { id = "close", label = "Goodbye", primary = false })
		return { name = data.name, text = data.greeting, choices = choices }
	end
	local lines = entry.lines
	local page = math.clamp(d.page, 1, math.max(#lines, 1))
	local text = lines[page] or ""
	local choices: { DialogueChoice } = {}
	if page < #lines then
		table.insert(choices, { id = "next", label = "Next", primary = true })
	elseif entry.action == "Offer" then
		local config = QuestConfig.get(entry.questId)
		if config then
			text ..= `\n\n{config.title}: {config.summary}`
		end
		table.insert(choices, { id = "accept", label = "Accept", primary = true })
	elseif entry.action == "TurnIn" then
		table.insert(choices, { id = "turnin", label = "Hand in", primary = true })
	end
	table.insert(
		choices,
		{ id = "back", label = if entry.action == "Offer" then "Not now" else "Back", primary = false }
	)
	return { name = data.name, text = text, choices = choices }
end

-- A dialogue button. Returns the request to send, if any.
function ProgressState.tapDialogue(state: State, id: string): Request?
	local d = state.dialogue
	if not (d.open and d.data) then
		return nil
	end
	local entry = dialogueEntry(state)
	if id == "close" then
		d.open = false
	elseif id == "back" then
		d.questId, d.page = nil, 1
	elseif id == "next" and entry then
		d.page = math.min(d.page + 1, #entry.lines)
	elseif string.sub(id, 1, 6) == "quest:" then
		local questId = string.sub(id, 7)
		for _, e in d.data.entries do
			if e.questId == questId then
				d.questId, d.page = questId, 1
			end
		end
	elseif id == "accept" and entry and entry.action == "Offer" then
		return { kind = "AcceptQuest", questId = entry.questId }
	elseif id == "turnin" and entry and entry.action == "TurnIn" then
		return { kind = "TurnIn", questId = entry.questId }
	else
		return nil
	end
	changed(state)
	return nil
end

-- A new dialogue from the server (the player used an NPC's prompt, or accepted or handed in a quest).
local function applyDialogue(state: State, dialogue: ProgressTypes.Dialogue)
	local d = state.dialogue
	local sameNpc = d.open and d.data ~= nil and d.data.npcId == dialogue.npcId
	local keep: Quests.NpcLine? = if sameNpc then dialogueEntry(state) else nil
	d.data = dialogue
	d.open = true
	state.spellbook.open = false
	state.questLog.open = false
	-- Stay on the same quest only if it is still offered the same way (after accepting it goes back to the list).
	local still = false
	if keep then
		for _, e in dialogue.entries do
			if e.questId == keep.questId and e.action == keep.action then
				still = true
			end
		end
	end
	if not still then
		d.questId, d.page = nil, 1
	end
end

function ProgressState.applyUpdate(state: State, update: ProgressTypes.Update, now: number)
	if type(update) ~= "table" or type(update.seq) ~= "number" or update.seq <= state.seq then
		return -- older than what we have
	end
	state.seq = update.seq
	local oldView = state.view
	state.view = update.view
	if update.view then
		questToasts(state, oldView, update.view, now)
	end
	if type(update.dialogue) == "table" then
		applyDialogue(state, update.dialogue)
	end
	-- Spells that just unlocked (a level-up, not picking a school): name them and point at the deck (U21).
	local newNames = {}
	if oldView and oldView.school ~= nil and update.view then
		for _, spellId in update.view.unlocked do
			if not table.find(oldView.unlocked, spellId) then
				state.newSpells[spellId] = true
				local spell = SpellConfig.get(spellId)
				table.insert(newNames, if spell then spell.displayName else spellId)
			end
		end
	end
	local hint = if #newNames > 0
		then {
			`New spell{if #newNames > 1 then "s" else ""}: {table.concat(newNames, ", ")}`,
			`Add {if #newNames > 1 then "them" else "it"} to your deck in the Spellbook.`,
		}
		else nil
	local reward = update.reward
	local leveled = reward ~= nil and reward.levelsGained ~= nil and reward.levelsGained > 0
	if reward then
		local line = ProgressState.rewardLine(reward)
		if line then
			table.insert(state.toasts, { lines = { line }, until_ = now + ProgressState.ToastSeconds, kind = "Reward" })
		end
		if leveled then
			local lines = { `Level {reward.newLevel}!` }
			local growth = ProgressState.growthLine(reward.newLevel - reward.levelsGained, reward.newLevel)
			if growth then
				lines[1] ..= `  {growth}` -- same line, so the message stays short (G26)
			end
			local title = update.view and ProgressState.title(update.view)
			if title and reward.newLevel == ProgressionConfig.MaxLevel then
				table.insert(lines, `New title: {title}`) -- G27
			end
			for _, l in hint or {} do
				table.insert(lines, l)
			end
			local topUp = (reward :: any).deckTopUp -- P17: the deck filled up (Profile.topUpDeck)
			if topUp then
				-- P17b: the first fill-up comes with the move to finite decks; later ones add new spells.
				local first = reward.newLevel - reward.levelsGained < ProgressionConfig.FiniteDeck.FromLevel
				table.insert(
					lines,
					if first
						then `Your deck grew by {topUp} cards. From now on each card is used once per fight.`
						else `Your deck grew by {topUp} cards, with your new spells.`
				)
			end
			table.insert(state.toasts, {
				lines = lines,
				until_ = now + ProgressState.ToastSeconds + (if hint then 3 else 1),
				kind = "LevelUp",
			})
		end
	end
	if hint and not leveled then
		table.insert(state.toasts, { lines = hint, until_ = now + ProgressState.ToastSeconds + 3, kind = "LevelUp" })
	end
	if update.reason then
		table.insert(
			state.toasts,
			{ lines = { update.reason }, until_ = now + ProgressState.ToastSeconds, kind = "Problem" }
		)
	end
	-- First visit: open the school picker once, until the player picks or puts it off.
	state.picker.sentAt = nil -- P10j: the server has answered (a refusal says why in a toast)
	local view = update.view
	if view and view.school == nil and not state.picker.dismissed then
		state.picker.open = true
	elseif view and view.school ~= nil then
		state.picker.open = false
	end
	-- Keep unsaved deck edits, but drop spells the server says aren't allowed any more.
	if state.spellbook.open and view then
		for spellId in state.spellbook.draft do
			if not table.find(view.unlocked, spellId) then
				state.spellbook.draft[spellId] = nil
			end
		end
	end
	changed(state)
end

-- Drops toasts whose time is up. Returns the ones still showing, oldest first.
function ProgressState.toasts(state: State, now: number): { Toast }
	local before = #state.toasts
	for i = #state.toasts, 1, -1 do
		if state.toasts[i].until_ <= now then
			table.remove(state.toasts, i)
		end
	end
	if #state.toasts ~= before then
		changed(state)
	end
	return state.toasts
end

-- School picker -------------------------------------------------------------------------------------------------

function ProgressState.chooseSchoolCard(state: State, school: string)
	if table.find(ProgressionConfig.Schools, school :: any) then
		state.picker.choice = school
		changed(state)
	end
end

-- P10j: how long the picker waits for the server's answer before the button can send again (a lost request).
ProgressState.PickerWaitSeconds = 5

-- True while a school request is on its way (the button shows it and sends nothing more).
function ProgressState.choosingSchool(state: State, now: number): boolean
	local sentAt = state.picker.sentAt
	return sentAt ~= nil and now - sentAt < ProgressState.PickerWaitSeconds
end

-- P10j: sends once, then waits for the server's answer (playtest: an autoclicker spamming this button left the picker
-- stuck). `now` is os.clock(); without it (tests) there is no wait.
function ProgressState.confirmSchool(state: State, now: number?): Request?
	local choice = state.picker.choice
	if not (state.picker.open and choice and state.view and state.view.school == nil) then
		return nil
	end
	if now then
		if ProgressState.choosingSchool(state, now) then
			return nil
		end
		state.picker.sentAt = now
		changed(state)
	end
	return { kind = "ChooseSchool", school = choice }
end

-- Call every frame: no answer in time (the request was lost), so the button can send again.
function ProgressState.expireSchoolWait(state: State, now: number)
	if state.picker.sentAt and not ProgressState.choosingSchool(state, now) then
		state.picker.sentAt = nil
		changed(state)
	end
end

-- "a Glacier wizard", "an Ember wizard".
function ProgressState.wizardOf(school: string): string
	local first = string.lower(string.sub(school, 1, 1))
	local article = if string.find("aeiou", first, 1, true) then "an" else "a"
	return `{article} {school} wizard`
end

function ProgressState.decideLater(state: State)
	state.picker.open = false
	state.picker.dismissed = true
	state.picker.confirming, state.picker.exploring, state.picker.hover = false, false, nil
	changed(state)
end

-- P10k: previewing a school (pointed at, or picked) is separate from choosing it (the confirm step).
function ProgressState.hoverSchool(state: State, school: string?)
	local valid = if school and table.find(ProgressionConfig.Schools, school :: any) then school else nil
	if state.picker.hover ~= valid then
		state.picker.hover = valid
		changed(state)
	end
end

-- The school the screen shows: the one pointed at, else the one picked, else the first.
function ProgressState.previewSchool(state: State): string
	return state.picker.hover or state.picker.choice or ProgressionConfig.Schools[1]
end

function ProgressState.askToConfirm(state: State)
	if state.picker.choice and not state.picker.confirming then
		state.picker.confirming, state.picker.exploring = true, false
		changed(state)
	end
end

function ProgressState.cancelConfirm(state: State)
	if state.picker.confirming then
		state.picker.confirming = false
		changed(state)
	end
end

function ProgressState.exploreSpells(state: State, on: boolean)
	if state.picker.exploring ~= on then
		state.picker.exploring = on
		changed(state)
	end
end

-- From the badge's "Choose school" button.
function ProgressState.reopenPicker(state: State)
	if state.view and state.view.school == nil then
		state.picker.open = true
		changed(state)
	end
end

-- Starter spells for a school, for the picker cards.
function ProgressState.starterSpells(school: string): { string }
	local names = {}
	for spellId in ProgressionConfig.StarterDecks[school :: any] or {} do
		local spell = SpellConfig.get(spellId)
		if spell then
			table.insert(names, spell.displayName)
		end
	end
	table.sort(names)
	return names
end

-- The school's own spells that unlock sooner for its students than for other schools, as "Name at level N (others M)".
function ProgressState.schoolSpells(school: string): { string }
	local rows = {}
	for _, spell in SpellConfig.All do
		local unlock = ProgressionConfig.Unlocks[spell.id]
		if spell.school == school and unlock and unlock.own < unlock.other then
			table.insert(rows, { level = unlock.own, other = unlock.other, name = spell.displayName })
		end
	end
	table.sort(rows, function(a, b)
		return if a.level == b.level then a.name < b.name else a.level < b.level
	end)
	local lines = {}
	for _, row in rows do
		table.insert(lines, `{row.name} at level {row.level} (others {row.other})`)
	end
	return lines
end

-- Spellbook ----------------------------------------------------------------------------------------------------

function ProgressState.openSpellbook(state: State, tab: ("Deck" | "Items" | "Reactions")?)
	local view = state.view
	if not view then
		return
	end
	state.spellbook.open = true
	state.questLog.open = false
	-- With new spells waiting, the Spellbook button opens on the deck.
	state.spellbook.tab = tab or (if next(state.newSpells) ~= nil then "Deck" else state.spellbook.tab)
	state.spellbook.draft = table.clone(view.deck)
	changed(state)
end

function ProgressState.closeSpellbook(state: State)
	if state.spellbook.tab == "Deck" then
		table.clear(state.newSpells) -- they've seen the deck list with the new spells marked
	end
	state.spellbook.open = false
	changed(state)
end

-- Whether the Spellbook button should say there is something new in it.
function ProgressState.hasNewSpells(state: State): boolean
	return next(state.newSpells) ~= nil
end

function ProgressState.setTab(state: State, tab: "Deck" | "Items" | "Reactions")
	state.spellbook.tab = tab
	changed(state)
end

local function draftTotal(draft: { [string]: number }): number
	local total = 0
	for _, copies in draft do
		total += copies
	end
	return total
end

function ProgressState.spellRows(state: State): { SpellRow }
	local view = state.view
	local rows = {}
	if not view then
		return rows
	end
	local data = asProfile(view)
	local limits = Profile.deckLimits(data)
	local draft = state.spellbook.draft
	local total = draftTotal(draft)
	for _, spell in SpellConfig.All do
		local copies = draft[spell.id] or 0
		local unlocked = table.find(view.unlocked, spell.id) ~= nil
		local level = Profile.unlockLevel(data, spell.id)
		table.insert(rows, {
			spellId = spell.id,
			name = spell.displayName,
			school = spell.school,
			cost = spell.cost,
			copies = copies,
			unlocked = unlocked,
			lockText = if unlocked then nil elseif level then `Level {level}` else "Locked",
			canAdd = unlocked and copies < limits.copies and total < limits.max, -- P17: the player's deck rules
			canRemove = copies > 0,
			isNew = state.newSpells[spell.id] == true,
		})
	end
	return rows
end

function ProgressState.changeCopies(state: State, spellId: string, delta: number)
	for _, row in ProgressState.spellRows(state) do
		if row.spellId == spellId then
			if (delta > 0 and row.canAdd) or (delta < 0 and row.canRemove) then
				local copies = row.copies + (if delta > 0 then 1 else -1)
				state.spellbook.draft[spellId] = if copies > 0 then copies else nil
				changed(state)
			end
			return
		end
	end
end

-- Deck footer: total, whether it can be saved, and why not.
function ProgressState.deckStatus(state: State): { total: number, canSave: boolean, message: string }
	local view = state.view
	local draft = state.spellbook.draft
	local total = draftTotal(draft)
	local rules = if view then Profile.deckLimits(asProfile(view)) else nil -- P17
	local low = if rules then rules.min else ProgressionConfig.Deck.MinSize
	local high = if rules then rules.max else ProgressionConfig.Deck.MaxSize
	local limits = `{total} cards ({low}-{high})`
	if not view then
		return { total = total, canSave = false, message = limits }
	end
	if view.school == nil then
		return { total = total, canSave = false, message = "Choose a school first" }
	end
	local ok, reason = Profile.validateDeck(asProfile(view), draft)
	local same = true
	for spellId, copies in draft do
		if view.deck[spellId] ~= copies then
			same = false
		end
	end
	for spellId in view.deck do
		if draft[spellId] == nil then
			same = false
		end
	end
	if not ok then
		return {
			total = total,
			canSave = false,
			message = if total < low then `Add {low - total} more` else reason or limits,
		}
	end
	return { total = total, canSave = not same, message = if same then `{limits}, saved` else limits }
end

function ProgressState.saveDeck(state: State): Request?
	if not ProgressState.deckStatus(state).canSave then
		return nil
	end
	return { kind = "SetDeck", deck = table.clone(state.spellbook.draft) }
end

local function statText(item: ItemConfig.Item): string
	local parts = {}
	if item.slot then
		table.insert(parts, item.slot)
	end
	if item.stats.health then
		table.insert(parts, `+{item.stats.health} health`)
	end
	if item.stats.power then
		table.insert(parts, `+{item.stats.power}% power`)
	end
	if item.school then
		table.insert(parts, `{item.school} only`)
	end
	if item.slot and item.level > 1 then
		table.insert(parts, `level {item.level}`)
	end
	return table.concat(parts, "  ·  ")
end

function ProgressState.itemRows(state: State): { ItemRow }
	local view = state.view
	local rows = {}
	if not view then
		return rows
	end
	local data = asProfile(view)
	for _, item in ItemConfig.All do
		local count = view.inventory[item.id] or 0
		if count > 0 then
			local equipped = item.slot ~= nil and view.equipped[item.slot :: string] == item.id
			local canEquip, reason = Inventory.canEquip(data, item.id)
			table.insert(rows, {
				itemId = item.id,
				name = item.displayName,
				detail = if item.slot then statText(item) else item.description,
				count = count,
				equipped = equipped,
				canEquip = canEquip and not equipped,
				reason = if canEquip or equipped then nil else reason,
			})
		end
	end
	return rows
end

function ProgressState.tapItem(state: State, itemId: string): Request?
	for _, row in ProgressState.itemRows(state) do
		if row.itemId == itemId then
			local item = ItemConfig.get(itemId) :: ItemConfig.Item
			if row.equipped then
				return { kind = "Unequip", slot = item.slot :: string }
			elseif row.canEquip then
				return { kind = "Equip", itemId = itemId }
			end
		end
	end
	return nil
end

-- What the player starts a battle with (G26), for the Spellbook's Items tab. Nil before the first update.
function ProgressState.battleStatsText(state: State): string?
	local stats = state.view and state.view.battleStats
	if not stats then
		return nil
	end
	local parts = { `{stats.health} health`, `{stats.energy} energy at the start` }
	if stats.power ~= 0 then
		table.insert(parts, `+{stats.power}% power`)
	end
	return "In battle: " .. table.concat(parts, "  ·  ")
end

-- What a level-up adds (G26), e.g. "+10 max health, +1 starting energy", or nil.
function ProgressState.growthLine(oldLevel: number, newLevel: number): string?
	local parts = {}
	local health = ProgressionConfig.levelHealth(newLevel) - ProgressionConfig.levelHealth(oldLevel)
	if health > 0 then
		table.insert(parts, `+{health} max health`)
	end
	local energy = ProgressionConfig.levelEnergy(newLevel) - ProgressionConfig.levelEnergy(oldLevel)
	if energy > 0 then
		table.insert(parts, `+{energy} starting energy`)
	end
	return if #parts > 0 then table.concat(parts, ", ") else nil
end

-- The title a player has earned (G27): their school's at the max level, otherwise nil.
function ProgressState.title(view: ProgressTypes.ProgressView): string?
	if view.level < ProgressionConfig.MaxLevel or not view.school then
		return nil
	end
	return (ProgressionConfig.Titles :: any)[view.school]
end

-- Badge text.
function ProgressState.badge(state: State): { level: string, xpFraction: number, xpText: string, currency: string }?
	local view = state.view
	if not view then
		return nil
	end
	local need = view.xpToNext
	return {
		level = `Level {view.level}`,
		xpFraction = if need then math.clamp(view.xp / need, 0, 1) else 1,
		-- At the max level the XP line shows the school's title instead (G27).
		xpText = if need then `{view.xp} / {need} XP` else ProgressState.title(view) or "Max level",
		currency = `{view.currency} {ProgressionConfig.Currency.Name}`,
	}
end

-- P10m: the developer panel. Only shown when the server says this player may use it (ProgressView.dev); the server
-- checks again on every request, so this is convenience, not security.
function ProgressState.isDev(state: State): boolean
	return state.view ~= nil and state.view.dev == true
end

function ProgressState.openDev(state: State)
	if ProgressState.isDev(state) and not state.dev.open then
		state.dev.open = true
		changed(state)
	end
end

function ProgressState.closeDev(state: State)
	if state.dev.open or state.dev.armed then
		state.dev.open, state.dev.armed = false, nil
		changed(state)
	end
end

-- A tap on an action. Confirm actions only arm on the first tap and send on a second within ConfirmSeconds.
-- "Quest: next step" works on the followed quest (the one the tracker and arrow show).
function ProgressState.devPress(state: State, actionId: string, now: number): ProgressTypes.Request?
	local action = DevActions.get(actionId)
	if not (action and ProgressState.isDev(state)) then
		return nil
	end
	if action.confirm and not (state.dev.armed == actionId and now <= state.dev.armedUntil) then
		state.dev.armed, state.dev.armedUntil = actionId, now + DevActions.ConfirmSeconds
		changed(state)
		return nil
	end
	if state.dev.armed then
		state.dev.armed = nil
		changed(state)
	end
	local followed = ProgressState.tracked(state)
	return {
		kind = "Dev",
		action = actionId,
		questId = if actionId == "QuestStep" and followed then followed.questId else nil,
	}
end

-- The waiting second tap ran out: the button reads as usual again.
function ProgressState.expireDevArm(state: State, now: number)
	if state.dev.armed and now > state.dev.armedUntil then
		state.dev.armed = nil
		changed(state)
	end
end

function ProgressState.devLabel(state: State, actionId: string): string
	local action = DevActions.get(actionId)
	local label = if action then action.label else actionId
	return if state.dev.armed == actionId then `Tap again: {label}` else label
end

return table.freeze(ProgressState)
