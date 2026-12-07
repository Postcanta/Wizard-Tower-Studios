--!strict
-- What the progress screens show and what each tap does (U20). Owner: U. Pure: no Instances, so it runs in tests.
-- Holds the latest view from the server (ProgressTypes.Update), the reward messages to show, and the player's
-- unsaved spellbook edits. Taps return the request to send (or nil). The server re-checks everything.

local Inventory = require("@game/ReplicatedStorage/Shared/Progression/Inventory")
local ItemConfig = require("@game/ReplicatedStorage/Shared/Progression/ItemConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

type View = ProgressTypes.ProgressView
type Request = ProgressTypes.Request

export type Toast = { lines: { string }, until_: number, kind: "Reward" | "LevelUp" | "Problem" }

export type State = {
	view: View?,
	seq: number,
	version: number, -- bumps on every change, so the screens redraw only when needed
	toasts: { Toast },
	picker: { open: boolean, choice: string?, dismissed: boolean },
	spellbook: { open: boolean, tab: "Deck" | "Items", draft: { [string]: number } },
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

-- One line per school for the picker. Original copy.
ProgressState.SchoolBlurbs = table.freeze({
	Ember = "Fire that keeps burning. Hit hard, then let the flames finish the job.",
	Glacier = "Ice and crystal. Heavy single hits, and shields to protect your friends.",
	Tempest = "Wild lightning. Big swings, and storms that strike every enemy.",
})

function ProgressState.new(): State
	return {
		view = nil,
		seq = 0,
		version = 0,
		toasts = {},
		picker = { open = false, choice = nil, dismissed = false },
		spellbook = { open = false, tab = "Deck", draft = {} },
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

function ProgressState.applyUpdate(state: State, update: ProgressTypes.Update, now: number)
	if type(update) ~= "table" or type(update.seq) ~= "number" or update.seq <= state.seq then
		return -- older than what we have
	end
	state.seq = update.seq
	state.view = update.view
	local reward = update.reward
	if reward then
		local line = ProgressState.rewardLine(reward)
		if line then
			table.insert(state.toasts, { lines = { line }, until_ = now + ProgressState.ToastSeconds, kind = "Reward" })
		end
		if reward.levelsGained and reward.levelsGained > 0 then
			table.insert(state.toasts, {
				lines = { `Level {reward.newLevel}!`, "New spells may be ready in your Spellbook." },
				until_ = now + ProgressState.ToastSeconds + 1,
				kind = "LevelUp",
			})
		end
	end
	if update.reason then
		table.insert(
			state.toasts,
			{ lines = { update.reason }, until_ = now + ProgressState.ToastSeconds, kind = "Problem" }
		)
	end
	-- First visit: open the school picker once, until the player picks or puts it off.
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

function ProgressState.confirmSchool(state: State): Request?
	local choice = state.picker.choice
	if not (state.picker.open and choice and state.view and state.view.school == nil) then
		return nil
	end
	return { kind = "ChooseSchool", school = choice }
end

function ProgressState.decideLater(state: State)
	state.picker.open = false
	state.picker.dismissed = true
	changed(state)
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

-- A school's own spells and the level each unlocks for its students (sooner than for other schools).
function ProgressState.schoolSpells(school: string): { string }
	local rows = {}
	for _, spell in SpellConfig.All do
		local unlock = ProgressionConfig.Unlocks[spell.id]
		if spell.school == school and unlock then
			table.insert(rows, { level = unlock.own, other = unlock.other, name = spell.displayName })
		end
	end
	table.sort(rows, function(a, b)
		return if a.level == b.level then a.name < b.name else a.level < b.level
	end)
	local lines = {}
	for _, row in rows do
		table.insert(
			lines,
			if row.level < row.other
				then `{row.name}: level {row.level} (others: {row.other})`
				else `{row.name}: level {row.level}`
		)
	end
	return lines
end

-- Spellbook ----------------------------------------------------------------------------------------------------

function ProgressState.openSpellbook(state: State, tab: ("Deck" | "Items")?)
	local view = state.view
	if not view then
		return
	end
	state.spellbook.open = true
	state.spellbook.tab = tab or state.spellbook.tab
	state.spellbook.draft = table.clone(view.deck)
	changed(state)
end

function ProgressState.closeSpellbook(state: State)
	state.spellbook.open = false
	changed(state)
end

function ProgressState.setTab(state: State, tab: "Deck" | "Items")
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
			canAdd = unlocked and copies < ProgressionConfig.Deck.MaxCopies and total < ProgressionConfig.Deck.MaxSize,
			canRemove = copies > 0,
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
	local limits = `{total} cards ({ProgressionConfig.Deck.MinSize}-{ProgressionConfig.Deck.MaxSize})`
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
			message = if total < ProgressionConfig.Deck.MinSize
				then `Add {ProgressionConfig.Deck.MinSize - total} more`
				else reason or limits,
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
		xpText = if need then `{view.xp} / {need} XP` else "Max level",
		currency = `{view.currency} {ProgressionConfig.Currency.Name}`,
	}
end

return table.freeze(ProgressState)
