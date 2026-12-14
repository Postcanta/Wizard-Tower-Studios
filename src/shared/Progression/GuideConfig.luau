--!strict
-- P10c: the guided first battle and the battle tips (onboarding). Owner: G. Data and small rules, no Roblox calls.
--
-- A new player's first solo fight at the Battle Gate or the Sentinel Stone (the plain Hollow Sentinel) becomes the
-- guided battle against the Training Sentinel, whose rounds follow a script (BattleRules). Fights with friends, and
-- every other start point, stay as they are. Short tips point at the hand, energy, targets, enemy plans and team-ups
-- the first time each matters, in any battle; each shows once per player. "Skip tips" ends them all, and the guided
-- battle with them. All of it is saved as Profile.claimed keys, so no save migration is needed.

export type Anchor = "TopBar" | "Hand" | "MyRow" | "Enemies" | "Deck" | "Wand"

export type Tip = {
	id: string,
	anchor: Anchor, -- the HUD region it points at (HudLayout)
	title: string,
	text: string,
	-- P17: a tip for later in the game (the move to finite decks at ProgressionConfig.FiniteDeck.FromLevel): it shows
	-- the first time it matters whenever that is, past the first battles too, and "Skip tips" (early on) doesn't skip it.
	late: boolean?,
}

local GuideConfig = {}

GuideConfig.Encounter = "training_sentinel" -- BattleRules.Encounters: the guided battle
GuideConfig.Replaces = "hollow_sentinel" -- a new player's first solo fight here becomes the guided battle
GuideConfig.DoneKey = "guide:first_battle" -- Profile.claimed: the guided battle won, or the tips skipped
GuideConfig.SkippedKey = "guide:skipped" -- Profile.claimed: the player chose "Skip tips"
-- Tips show only in a player's first this-many battles (and in the guided battle), so players who were here before
-- the guide don't get them.
GuideConfig.TipBattles = 10
-- Studio only: this attribute (true) on ServerScriptService previews the guide on any save (CombatServer): a solo fight
-- at the Gate or the Stone is the guided battle, and every tip shows again each session. For playtests.
GuideConfig.PreviewAttribute = "GuidePreview"

-- In the order they are offered when more than one could show.
local TIPS: { Tip } = {
	{
		id = "welcome",
		anchor = "TopBar",
		title = "Your first battle",
		text = "This Training Sentinel is here to practise on. A few tips will show you the basics. Skip them any time.",
	},
	{
		id = "hand",
		anchor = "Hand",
		title = "Your spells",
		text = "These cards are your spells. The number on each is the energy it costs. Tap or click one to use it.",
	},
	{
		id = "target",
		anchor = "Enemies",
		title = "Pick a target",
		text = "Now choose who it hits: tap or click an enemy here or in the arena. Spells that help go on your side.",
	},
	{
		id = "energy",
		anchor = "MyRow",
		title = "Energy",
		text = "Your energy is here. You get more every round: spend it now, or pass to save up for a bigger spell.",
	},
	{
		id = "plans",
		anchor = "Enemies",
		title = "Enemy plans",
		text = "Enemies show what they will do this round. A charged attack winds up first: shield or heal before it lands.",
	},
	{
		id = "teamups",
		anchor = "Hand",
		title = "Team-ups",
		text = 'With friends, some spells set off a team-up after an ally\'s school. Look for "Sets off" on a card.',
	},
	-- P17: the short deck tutorial, in a player's first fights with a finite deck (from level 3).
	{
		id = "deck_finite",
		anchor = "Deck",
		title = "Your deck runs out now",
		text = "From level 3, each card is used once per fight. This shows how many are left to draw. Tap it to see your deck.",
		late = true,
	},
	{
		id = "deck_discard",
		anchor = "Deck",
		title = "Discard",
		text = "Don't need this card now? Tap Discard to throw it away and draw a fresh one. It doesn't use your turn.",
		late = true,
	},
	{
		id = "wand",
		anchor = "Wand",
		title = "Your wand",
		text = "No card worth playing? Tap Wand, then an enemy, for a small free hit. It uses your turn, but no card or energy.",
		late = true,
	},
}

local byId: { [string]: Tip } = {}
for _, tip in TIPS do
	byId[tip.id] = table.freeze(tip)
end

GuideConfig.Tips = table.freeze(TIPS)
GuideConfig.ById = table.freeze(byId)

-- The Profile.claimed key that marks a tip as seen.
function GuideConfig.tipKey(tipId: string): string
	return `tip:{tipId}`
end

type Progress = { claimed: { [string]: boolean }, stats: { battlesWon: number, battlesLost: number } }

-- Whether this player's next solo fight at GuideConfig.Replaces should be the guided battle: not done, not skipped,
-- and never won a battle (so players from before the guide keep their usual fights; losing it offers it again).
function GuideConfig.needsGuide(data: Progress): boolean
	return not data.claimed[GuideConfig.DoneKey] and data.stats.battlesWon == 0
end

-- The encounter a group that used a start point of `encounterId` fights: the guided battle for one new player alone
-- at GuideConfig.Replaces (`soloNeedsGuide`: needsGuide for that player), else the start point's own.
function GuideConfig.encounterFor(encounterId: string, groupSize: number, soloNeedsGuide: boolean): string
	if encounterId == GuideConfig.Replaces and groupSize == 1 and soloNeedsGuide then
		return GuideConfig.Encounter
	end
	return encounterId
end

-- Whether tips may still show for this player (see TipBattles).
function GuideConfig.tipsOn(data: Progress): boolean
	if data.claimed[GuideConfig.SkippedKey] then
		return false
	end
	return GuideConfig.needsGuide(data) or data.stats.battlesWon + data.stats.battlesLost < GuideConfig.TipBattles
end

-- The tips this player has seen, in GuideConfig.Tips order.
function GuideConfig.seen(data: Progress): { string }
	local list = {}
	for _, tip in TIPS do
		if data.claimed[GuideConfig.tipKey(tip.id)] then
			table.insert(list, tip.id)
		end
	end
	return list
end

-- Marks a tip seen. Returns false for an unknown tip.
function GuideConfig.markSeen(data: Progress, tipId: string): boolean
	if not byId[tipId] then
		return false
	end
	data.claimed[GuideConfig.tipKey(tipId)] = true
	return true
end

-- "Skip tips": every tip seen, the guided battle done, and no more tips.
function GuideConfig.skip(data: Progress)
	for _, tip in TIPS do
		if not tip.late then -- P17: later tips stay
			data.claimed[GuideConfig.tipKey(tip.id)] = true
		end
	end
	data.claimed[GuideConfig.DoneKey] = true
	data.claimed[GuideConfig.SkippedKey] = true
end

return table.freeze(GuideConfig)
