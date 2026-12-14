--!strict
-- P10c: the guided first battle and the battle tips (GuideConfig, GuideTips, the Training Sentinel's script).
local Battle = require("@game/ServerScriptService/Server/Combat/Battle")
local BattleHub = require("@game/ServerScriptService/Server/Combat/BattleHub")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local CombatRules = require("@game/ServerScriptService/Server/Gameplay/CombatRules")
local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local GuideTips = require("../src/client/UI/GuideTips")
local HudLayout = require("../src/client/UI/HudLayout")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local ProgressTypes = require("@game/ReplicatedStorage/Shared/ProgressTypes")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

local function lowRng(): (number, number) -> number
	local counter = 0
	return function(min: number, max: number): number
		if max == 0xFFFFFF then
			counter += 1
			return counter
		end
		return min
	end
end

type Harness = { battle: Battle.Battle, batches: { any }, now: number }

local function trainingBattle(): Harness
	local h: Harness = { batches = {}, now = 0 } :: any
	local noop = function() end
	local enemies = BattleHub.encounterEnemies(GuideConfig.Encounter, 1)
	h.battle = Battle.new({
		battleId = "b1",
		players = { { id = "P1", displayName = "Player 1" } },
		enemies = enemies :: any,
		rules = CombatRules.new(),
		callbacks = {
			snapshot = noop,
			hand = noop,
			presentation = function(batch)
				table.insert(h.batches, batch)
			end,
		} :: any,
		clock = function()
			return h.now
		end,
		rng = lowRng(),
	})
	Battle.start(h.battle)
	return h
end

local function pass(h: Harness)
	h.now += 1
	Battle.submit(h.battle, "P1", { kind = "Pass", battleId = "b1", round = h.battle.round })
end

-- The enemy's events in the round that just resolved.
local function enemyEvents(h: Harness): { any }
	for i = #h.batches, 1, -1 do
		local first = h.batches[i].events[1]
		if first.kind == "PhaseChanged" and first.phase == "Resolve" then
			local list = {}
			for _, event in h.batches[i].events do
				if event.casterId == "E1" or event.sourceId == "E1" then
					table.insert(list, event)
				end
			end
			return list
		end
	end
	error("no resolve batch")
end

local function has(events: { any }, kind: string, spellId: string?): any
	for _, event in events do
		if event.kind == kind and (spellId == nil or event.spellId == spellId) then
			return event
		end
	end
	return nil
end

local function student(): Profile.ProfileData
	local data = Profile.new(0)
	Profile.chooseSchool(data, "Ember")
	return data
end

-- A view and snapshot just like the battle client gets (only the fields GuideTips reads).
local function battleView(round: number, opts: { [string]: any }?): (any, any)
	local o = opts or {}
	local cards = {}
	for i = 1, 4 do
		table.insert(cards, {
			cardId = `c{i}`,
			selected = o.picked == true and i == 1,
			face = { header = "", lines = {}, teamUps = if o.teamUps and i == 2 then { "Sets off: Wildfire" } else {} },
		})
	end
	local enemies = { { id = "E1", intent = o.intent, defeated = false } }
	local participants = { { id = "P1", kind = "Player" }, { id = "E1", kind = "Enemy", enemyKind = o.enemyKind } }
	if o.ally then
		table.insert(participants, { id = "P2", kind = "Player" })
	end
	local view = { visible = true, cards = cards, cardsLocked = false, enemies = enemies, party = {}, banner = nil }
	local snapshot = { phase = o.phase or "Planning", round = round, participants = participants }
	return view, snapshot
end

return function(T)
	T.test("P10c: the Training Sentinel follows its script: spark, ward, a telegraphed slam, release, spark", function()
		local h = trainingBattle()
		local enemy = Battle.participant(h.battle, "E1") :: Battle.Participant
		T.equal(enemy.enemyKind, "training_sentinel")
		T.equal(enemy.maxHealth, 450)
		T.equal(enemy.hand[1].spellId, "training_spark", "round 1 holds its spark")
		pass(h)
		local hit = has(enemyEvents(h), "SpellCast", "training_spark")
		T.truthy(hit and hit.targetId == "P1", "round 1: a spark at the player")
		pass(h)
		T.truthy(has(enemyEvents(h), "SpellCast", "training_ward"), "round 2: a ward on itself")
		T.equal(enemy.shield, 60)
		-- Round 3: the slam is planned (the snapshot shows it before anyone acts), then winds up.
		local row
		for _, p in Battle.snapshot(h.battle).participants do
			if p.id == "E1" then
				row = p
			end
		end
		T.equal(row.intents[1].spellId, "training_slam", "the slam is telegraphed in round 3")
		pass(h)
		T.truthy(has(enemyEvents(h), "ChargeStarted", "training_slam"), "round 3: winds up")
		local player = Battle.participant(h.battle, "P1") :: Battle.Participant
		local before = player.health
		pass(h)
		T.truthy(has(enemyEvents(h), "SpellCast", "training_slam"), "round 4: the slam lands")
		T.equal(before - player.health, 110, "110-130, lowest roll")
		pass(h)
		T.truthy(has(enemyEvents(h), "SpellCast", "training_spark"), "round 5: sparks again")
		pass(h)
		T.truthy(has(enemyEvents(h), "SpellCast", "training_spark"), "past the script: the last entry repeats")
		T.equal(h.battle.phase, "Planning", "still going: a new player has room to learn")
	end)

	T.test("P10c: the guided battle is gentle: a passing player still stands after the whole script", function()
		local h = trainingBattle()
		for _ = 1, 8 do
			pass(h)
		end
		local player = Battle.participant(h.battle, "P1") :: Battle.Participant
		T.truthy(player.health > player.maxHealth / 2, `health left {player.health}`)
	end)

	T.test("P10c: the training spells are enemies' own, never a player's", function()
		for _, id in { "training_spark", "training_ward", "training_slam" } do
			T.truthy(SpellConfig.ById[id], id)
			T.truthy(table.find(SpellConfig.Enemy, SpellConfig.ById[id]) ~= nil, `{id} is an enemy spell`)
			T.truthy(table.find(SpellConfig.All, SpellConfig.ById[id]) == nil, `{id} is no player's`)
		end
		T.equal(SpellConfig.ById.training_slam.charge, 1)
	end)

	T.test("P10c: only a new player alone at the Gate or the Stone gets the guided battle", function()
		local data = student()
		T.truthy(GuideConfig.needsGuide(data), "new player")
		T.equal(GuideConfig.encounterFor("hollow_sentinel", 1, true), "training_sentinel")
		T.equal(GuideConfig.encounterFor("hollow_sentinel", 2, true), "hollow_sentinel", "with friends: the real fight")
		T.equal(GuideConfig.encounterFor("thornling_thicket", 1, true), "thornling_thicket", "other start points")
		T.equal(GuideConfig.encounterFor("hollow_sentinel", 1, false), "hollow_sentinel")
		data.stats.battlesWon = 3
		T.equal(GuideConfig.needsGuide(data), false, "players from before the guide keep their fights")
		local lost = student()
		lost.stats.battlesLost = 1
		T.truthy(GuideConfig.needsGuide(lost), "a lost guided battle is offered again")
	end)

	T.test("P10c: winning the guided battle marks it done, pays a little, and doesn't count as a Sentinel", function()
		local data = student()
		local sent = {}
		local hub = ProgressHub.new({
			net = {
				fire = function(_, _, payload)
					table.insert(sent, payload)
				end,
			},
			getProfile = function()
				return data
			end,
			roll = function()
				return 0.1
			end,
			clock = function()
				return 0
			end,
		})
		local who = { UserId = 1, DisplayName = "New" }
		T.truthy(ProgressHub.needsGuide(hub, who))
		ProgressHub.battleFinished(hub, who, false, "training_sentinel", "f#1")
		T.truthy(ProgressHub.needsGuide(hub, who), "lost: offered again")
		ProgressHub.battleFinished(hub, who, true, "training_sentinel", "f#2")
		T.equal(ProgressHub.needsGuide(hub, who), false, "won: done")
		T.equal(sent[#sent].reward.xp, 30)
		T.equal(sent[#sent].view.guide.done, true)
		T.equal(data.quests.hollow_sentinel, nil, "no Sentinel quest progress")
	end)

	T.test("P10c: tip requests: seen tips are saved, unknown ones refused, Skip ends tips and the guide", function()
		local data = student()
		local sent = {}
		local hub = ProgressHub.new({
			net = {
				fire = function(_, _, payload)
					table.insert(sent, payload)
				end,
			},
			getProfile = function()
				return data
			end,
			roll = function()
				return 0.1
			end,
			clock = function()
				return #sent
			end,
		})
		local who = { UserId = 1, DisplayName = "New" }
		T.truthy(ProgressTypes.validateRequest({ kind = "SeenTip", tipId = "hand" }))
		T.equal(ProgressTypes.validateRequest({ kind = "SeenTip" }), nil, "a tip id is needed")
		T.equal(ProgressTypes.validateRequest({ kind = "SkipGuide", extra = 1 }), nil, "no extra fields")
		ProgressHub.onRequest(hub, who, { kind = "SeenTip", tipId = "hand" })
		T.equal(data.claimed["tip:hand"], true)
		T.equal(sent[#sent].view.guide.seen[1], "hand")
		T.equal(sent[#sent].view.guide.tipsOn, true)
		ProgressHub.onRequest(hub, who, { kind = "SeenTip", tipId = "free_gold" })
		T.equal(sent[#sent].reason, "unknown tip")
		T.equal(data.claimed["tip:free_gold"], nil)
		ProgressHub.onRequest(hub, who, { kind = "SkipGuide" })
		local guide = sent[#sent].view.guide
		T.equal(guide.tipsOn, false)
		T.equal(guide.done, true)
		local early = 0
		for _, tip in GuideConfig.Tips do
			early += if tip.late then 0 else 1
		end
		T.equal(#guide.seen, early, "every early tip (P17: the late deck tips stay for level 3)")
		T.equal(GuideConfig.needsGuide(data), false, "skipping skips the guided battle too")
		-- Saved as claimed keys: a reload keeps them.
		local reloaded = Profile.migrate(data, 0) :: Profile.ProfileData
		T.equal(reloaded.claimed[GuideConfig.SkippedKey], true)
		T.equal(reloaded.claimed["tip:hand"], true)
	end)

	T.test("P10c: Studio's preview shows the guide on a veteran's save", function()
		local data = student()
		data.stats.battlesWon = 40
		data.claimed[GuideConfig.DoneKey] = true
		data.claimed["tip:hand"] = true
		local preview = false
		local hub = ProgressHub.new({
			net = { fire = function() end },
			getProfile = function()
				return data
			end,
			roll = function()
				return 0.1
			end,
			clock = function()
				return 0
			end,
			guidePreview = function()
				return preview
			end,
		})
		local who = { UserId = 1, DisplayName = "Dev" }
		T.equal(ProgressHub.needsGuide(hub, who), false)
		T.equal(ProgressHub.view(data, ProgressHub.guidePreview(hub)).guide.tipsOn, false)
		preview = true
		T.truthy(ProgressHub.needsGuide(hub, who), "previewed: the guided battle")
		local guide = ProgressHub.view(data, ProgressHub.guidePreview(hub)).guide
		T.truthy(guide.tipsOn and #guide.seen == 0, "previewed: every tip again")
	end)

	T.test("P10c: tips are only for a player's first battles", function()
		local data = student()
		T.truthy(GuideConfig.tipsOn(data))
		data.claimed[GuideConfig.DoneKey] = true
		data.stats.battlesWon, data.stats.battlesLost = 6, 3
		T.truthy(GuideConfig.tipsOn(data), "9 battles")
		data.stats.battlesWon = 7
		T.equal(GuideConfig.tipsOn(data), false, "10 battles")
	end)

	T.test("P10c: the guided battle's tips, one at a time, each as it first matters", function()
		local g = GuideTips.new()
		local view, snap = battleView(1, { enemyKind = "training_sentinel", intent = "Next: Training Spark at you" })
		local tip = GuideTips.step(g, GuideTips.context(view, snap))
		T.equal(tip, nil, "nothing before the server's guide state")
		GuideTips.applyView(g, { tipsOn = true, seen = {}, done = false })
		tip = GuideTips.step(g, GuideTips.context(view, snap))
		T.equal(tip and tip.id, "welcome")
		T.equal(GuideTips.dismiss(g), "welcome")
		tip = GuideTips.step(g, GuideTips.context(view, snap))
		T.equal(tip and tip.id, "hand", "round 1: the plan isn't worth a tip yet")
		-- Picking a card covers the hand tip and brings up the target tip.
		view, snap = battleView(1, { enemyKind = "training_sentinel", picked = true })
		local newly
		tip, newly = GuideTips.step(g, GuideTips.context(view, snap))
		T.equal(tip and tip.id, "target")
		T.equal(table.concat(newly, ","), "hand", "the server hears the hand tip was seen")
		-- Choosing the target ends it; while the round plays, nothing shows.
		view, snap = battleView(1, { enemyKind = "training_sentinel" })
		tip, newly = GuideTips.step(g, GuideTips.context(view, snap, true))
		T.equal(tip, nil, "a round playing")
		T.equal(table.concat(newly, ","), "target")
		view, snap = battleView(2, { enemyKind = "training_sentinel", intent = "Next: Training Ward" })
		tip = GuideTips.step(g, GuideTips.context(view, snap))
		T.equal(tip and tip.id, "energy", "round 2")
		view, snap = battleView(3, { enemyKind = "training_sentinel", intent = "Next: Training Slam at you" })
		tip, newly = GuideTips.step(g, GuideTips.context(view, snap))
		T.equal(table.concat(newly, ","), "energy", "the round moved on")
		T.equal(tip and tip.id, "plans", "round 3: the charged blow")
		GuideTips.dismiss(g)
		T.equal(GuideTips.step(g, GuideTips.context(view, snap)), nil, "team-ups wait for a friend")
		-- Later, with a friend and a card that can team up.
		view, snap = battleView(1, { ally = true, teamUps = true })
		tip = GuideTips.step(g, GuideTips.context(view, snap))
		T.equal(tip and tip.id, "teamups")
	end)

	T.test("P10c: no tips once skipped, once off, or on the results screen", function()
		local g = GuideTips.new()
		GuideTips.applyView(g, { tipsOn = true, seen = {}, done = false })
		local view, snap = battleView(1, {})
		T.equal((GuideTips.step(g, GuideTips.context(view, snap)) :: any).id, "hand", "not guided: no welcome")
		view.banner = { outcome = "Victory" }
		T.equal(GuideTips.step(g, GuideTips.context(view, snap)), nil, "results screen")
		view.banner = nil
		GuideTips.skip(g)
		T.equal(GuideTips.step(g, GuideTips.context(view, snap)), nil, "skipped")
		local off = GuideTips.new()
		GuideTips.applyView(off, { tipsOn = false, seen = {}, done = true })
		T.equal(GuideTips.step(off, GuideTips.context(view, snap)), nil, "a veteran")
	end)

	T.test("P10c: a tip sits beside what it points at, on screen, on desktop and phone", function()
		for _, screen in
			{
				{ name = "desktop", w = 1920, h = 1022 },
				{ name = "laptop", w = 1280, h = 662 },
				{ name = "phone", w = 844, h = 390 },
				{ name = "small phone", w = 667, h = 375 },
			}
		do
			local layout = HudLayout.compute(screen.w, screen.h, { left = 0, top = 0, right = 0, bottom = 0 }, 2, 1, 1)
			for _, anchor in { "TopBar", "Hand", "MyRow", "Enemies" } do
				local p = GuideTips.place(layout, anchor :: any, screen.w, screen.h, 2)
				local tag = `{screen.name} {anchor}`
				local left = p.x - p.anchorX * p.width
				T.truthy(left >= 0 and left + p.width <= screen.w, `{tag}: across the screen`)
				T.truthy(p.width >= 240, `{tag}: room to read ({p.width})`)
				local h = p.highlight
				if anchor == "Hand" then
					T.truthy(p.anchorY == 1 and p.y <= h.y, `{tag}: above the hand`)
				elseif anchor == "TopBar" then
					T.truthy(p.anchorY == 0 and p.y >= h.y + h.h, `{tag}: below the top bar`)
				else
					local overlaps = left < h.x + h.w and left + p.width > h.x
					T.truthy(not overlaps, `{tag}: beside the panel, not over it`)
				end
			end
			T.truthy(layout.partyRows[2] ~= nil, `{screen.name}: a second party row`)
		end
	end)

	T.test("P17: the deck tips show from level 3 even after the first battles or Skip; one at a time", function()
		local g = GuideTips.new()
		GuideTips.applyView(g, { tipsOn = false, seen = {}, done = true })
		local ctx: any = {
			visible = true,
			planning = true,
			round = 4,
			guided = false,
			players = 1,
			picked = false,
			cards = 5,
			cardsLocked = false,
			teamUps = false,
			enemyPlans = false,
			finite = false,
			wand = false,
		}
		T.equal(GuideTips.step(g, ctx), nil, "nothing for a reshuffling deck")
		ctx.finite, ctx.wand = true, true
		T.equal((GuideTips.step(g, ctx) :: any).id, "deck_finite")
		T.equal(GuideTips.dismiss(g), "deck_finite")
		T.equal((GuideTips.step(g, ctx) :: any).id, "wand")
		GuideTips.dismiss(g)
		ctx.picked = true
		T.equal((GuideTips.step(g, ctx) :: any).id, "deck_discard")
	end)

	T.test("P10c: every tip has an id, anchor and words", function()
		for _, tip in GuideConfig.Tips do
			T.truthy(#tip.title > 0 and #tip.text > 0 and #tip.text <= 120, `{tip.id} words ({#tip.text})`)
			T.truthy(GuideConfig.ById[tip.id] == tip, tip.id)
		end
		T.truthy(BattleRules.Encounters[GuideConfig.Encounter], "the guided encounter exists")
		T.truthy(BattleRules.Encounters[GuideConfig.Replaces], "and the one it stands in for")
	end)
end
