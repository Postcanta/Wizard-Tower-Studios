--!strict
-- P8b: status chips on the battle rows, and the fighter details panel.
local BattleState = require("../src/client/UI/BattleState")
local CombatFixtures = require("@game/ReplicatedStorage/Shared/CombatFixtures")
local HudLayout = require("../src/client/UI/HudLayout")
local StatusArt = require("../src/shared/Art/StatusArt")
local StatusChips = require("../src/client/UI/StatusChips")

local NOW = (CombatFixtures.planningSnapshot().phaseDeadline :: number) - 24

local function ready(): BattleState.State
	local state = BattleState.new()
	BattleState.applySnapshot(state, CombatFixtures.planningSnapshot())
	BattleState.applyHand(state, CombatFixtures.privateHand())
	return state
end

local function keys(chips: { StatusChips.Chip }): string
	local list = {}
	for _, chip in chips do
		table.insert(list, chip.key)
	end
	return table.concat(list, ",")
end

-- Estimate like the HUD's measure: Gotham 14 px is about 7.2 px a character, plus the chip padding.
local function estimate(text: string): number
	return math.ceil((utf8.len(text) :: number) * 7.2) + 11
end

-- A row with every status at once.
local function everything(): any
	return {
		id = "X",
		name = "Everything",
		healthText = "300 / 700",
		connected = true,
		defeated = false,
		isEnemy = true,
		intent = "Next: Hollow Slam lands on you this round!",
		intentDanger = true,
		burnTurns = 2,
		burnDamage = 110,
		burnStacks = 2,
		frozen = true,
		frozenTurns = 1,
		stunned = true,
		weakness = 20,
		mark = 50,
		vulnerable = 30,
		shield = 120,
		ward = "Veiled (1)",
		reflect = 80,
		taunting = true,
		tauntTurns = 1,
		guard = 40,
		charm = 20,
		regenTurns = 3,
		bondTurns = 2,
		haste = 1,
		hasteTurns = 2,
		delay = 2,
		delayTurns = 2,
		momentum = 2,
		vitality = 1,
		storm = "4/6",
		energy = 5,
		weakTo = "Glacier",
	}
end

return function(T)
	T.test("P8b: rows carry chips: the burning enemy and the shielded player", function()
		local view = BattleState.view(ready(), NOW)
		local me, enemy = view.party[1], view.enemies[1]
		T.equal(keys(me.chips), "Shield")
		T.equal(me.chips[1].text, "Shield 60")
		T.equal(enemy.burnDamage, 40)
		T.equal(enemy.chips[1].key, "Burn")
		T.equal(enemy.chips[1].text, "Burn 2")
		T.truthy(string.find(enemy.chips[1].detail, "takes 40 damage", 1, true), enemy.chips[1].detail)
	end)

	T.test("P8b: every status has a chip and a sentence; the telegraph comes first", function()
		local chips = StatusChips.forRow(everything())
		T.equal(
			keys(chips),
			"Intent,Burn,Frozen,Stunned,Weakness,Mark,Vulnerable,Shield,Ward,Reflect,Taunt,Guard,Charm,Regen,Bond,Haste,Slow,Momentum,Vitality,Storm,WeakTo"
		)
		T.equal(chips[1].text, "⚠ Hollow Slam lands on you this round!")
		for _, chip in chips do
			T.truthy(#chip.detail > 10, `{chip.key} detail`)
			T.truthy(chip.text ~= "", `{chip.key} text`)
			T.truthy(#chip.short <= #chip.text, `{chip.key} short`)
		end
		local short = {}
		for _, chip in chips do
			short[chip.key] = chip.short
		end
		T.equal(short.Momentum, "Mom 2")
		T.equal(short.Ward, "Veil 1")
		T.equal(short.WeakTo, "Weak: Gla")
	end)

	T.test("A6: chips carry an icon, stack counts and rounds left; damage and turn-order boosts read apart", function()
		local chips = StatusChips.forRow(everything())
		local by = {}
		for _, chip in chips do
			by[chip.key] = chip
			if chip.key ~= "Intent" and chip.key ~= "WeakTo" then
				T.truthy(chip.icon ~= nil and StatusArt.Statuses[chip.icon] ~= nil, `{chip.key} has a status icon`)
			end
		end
		T.equal(by.Burn.count, 2, "two burns")
		T.equal(by.Burn.rounds, nil, "its words already say its rounds (Burn 2)")
		T.truthy(string.find(by.Burn.detail, "2 burns", 1, true) ~= nil, by.Burn.detail)
		T.equal(by.Momentum.count, nil, "its words already say its charges (Momentum 2)")
		T.equal(by.Haste.rounds, 2, "Haste +1 says how much, the badge how long")
		T.equal(by.Taunt.rounds, 1)
		T.equal(by.Frozen.rounds, 1)
		T.equal(by.Stunned.icon, "Interrupt")
		T.truthy(by.Charm.icon ~= by.Haste.icon, "a damage boost and a haste never share an icon")
		T.truthy(string.find(by.Charm.text, "Power", 1, true) ~= nil, by.Charm.text)
		T.truthy(string.find(by.Charm.detail, "damage", 1, true) ~= nil, by.Charm.detail)
		T.truthy(string.find(by.Haste.detail, "turn order only, not damage", 1, true) ~= nil, by.Haste.detail)
		T.truthy(string.find(by.Slow.detail, "turn order only, not damage", 1, true) ~= nil, by.Slow.detail)
		T.equal(by.Shield.rounds, nil, "a shield lasts until it breaks: no rounds badge")
		local icons = {}
		for _, chip in chips do
			if chip.icon then
				T.truthy(icons[chip.icon] == nil, `{chip.icon} is on one chip only`)
				icons[chip.icon] = true
			end
		end
	end)

	T.test("P8b: chips fit the row; the rest fold into +N; a long first chip always shows", function()
		local chips = StatusChips.forRow(everything())
		local shown, hidden = StatusChips.fit(chips, 400, estimate, 4)
		T.truthy(#shown >= 1 and hidden > 0, `{#shown} shown, {hidden} hidden`)
		T.equal(#shown + hidden, #chips)
		local used = 0
		for _, chip in shown do
			used += estimate(chip.text) + 4
		end
		T.truthy(used + estimate(`+{hidden}`) <= 400 + estimate(chips[1].text), "within the row")
		local one, rest = StatusChips.fit(chips, 30, estimate, 4)
		T.equal(#one, 1, "the telegraph stays")
		T.equal(rest, #chips - 1)
		local all, none = StatusChips.fit({ chips[2], chips[7] }, 400, estimate, 4)
		T.equal(#all, 2)
		T.equal(none, 0)
		-- On the smallest phone a player's usual chips fit side by side.
		local layout = HudLayout.compute(705, 338, { left = 0, top = 58, right = 0, bottom = 0 }, 2, 1)
		local width = layout.partyRows[1].w - 16
		local mine = StatusChips.forRow({
			isEnemy = false,
			burnTurns = 0,
			shield = 120,
			momentum = 2,
			energy = 6,
		})
		for _, chip in mine do
			chip.text = chip.short -- the HUD's narrow-row words
		end
		local fits, left = StatusChips.fit(mine, width, estimate, 4)
		T.truthy(#fits >= 2, `{#fits} of {#mine} fit in {width} px (+{left})`)
	end)

	T.test("P8b: fighter details: health, a line per status, and the team-ups its statuses allow", function()
		local details = StatusChips.details(everything())
		T.equal(details.title, "Everything")
		T.equal(details.titleColor, "EnemyLight")
		T.equal(details.header, "Health 300 / 700")
		T.equal(#details.lines, #StatusChips.forRow(everything()))
		T.equal(details.lines[1], "Next: Hollow Slam lands on you this round!")
		local hints = table.concat(details.teamUps, "|")
		T.truthy(string.find(hints, "Burning: an ally's Glacier spell can set off Thermal Shatter", 1, true), hints)
		T.truthy(string.find(hints, "Slowed: an ally's Tempest spell can set off Thunderstorm", 1, true), hints)
		local calm = StatusChips.details({
			name = "Calm",
			healthText = "700 / 700",
			connected = false,
			defeated = false,
			isEnemy = false,
			burnTurns = 0,
			shield = 0,
			momentum = 1,
			energy = 2,
		})
		T.equal(calm.header, "Health 700 / 700 · Energy 2 (+2 a round, up to 8) · Away")
		T.equal(calm.titleColor, "Gold")
		T.equal(calm.teamUps[1], "Momentum: an ally's Verdant spell can set off Second Wind")
	end)

	T.test("P8b: hovering or holding a row shows that fighter; a held row comes first", function()
		local state = ready()
		BattleState.hoverRow(state, "E1")
		local view = BattleState.view(state, NOW)
		T.equal((view.inspect :: any).title, "Hollow Sentinel")
		T.equal(view.inspectHeld, false)
		-- A hovered card grows with its own details instead (P8a2): the panel keeps the row; a held row beats it.
		local bolt = CombatFixtures.privateHand().cards[1].cardId
		BattleState.hoverCard(state, bolt)
		T.equal((BattleState.view(state, NOW).inspect :: any).title, "Hollow Sentinel")
		BattleState.holdRow(state, "P1")
		view = BattleState.view(state, NOW)
		T.equal((view.inspect :: any).title, "Player One (you)")
		T.equal(view.inspectHeld, true)
		BattleState.holdRow(state, nil)
		BattleState.hoverCard(state, nil)
		BattleState.hoverRow(state, nil)
		T.equal(BattleState.view(state, NOW).inspect, nil)
	end)
end
