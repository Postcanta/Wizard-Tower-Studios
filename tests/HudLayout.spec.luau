--!strict
local HudLayout = require("../src/client/UI/HudLayout")
local SpellConfig = require("../src/shared/Spells/SpellConfig")
local SpellDetails = require("../src/shared/Spells/SpellDetails")

type Rect = HudLayout.Rect

-- Landscape screens with Roblox's top-bar inset (58) plus device notches/home bar where the device has them.
local SCREENS = {
	-- Samsung Galaxy A06 as the Device Simulator shows it (ALL11 phone test): the shortest phone screen.
	{ name = "Galaxy A06 705x338", w = 705, h = 338, insets = { left = 0, top = 58, right = 0, bottom = 0 } },
	{ name = "small phone 667x375", w = 667, h = 375, insets = { left = 0, top = 58, right = 0, bottom = 0 } },
	{ name = "notched phone 844x390", w = 844, h = 390, insets = { left = 47, top = 58, right = 47, bottom = 21 } },
	{ name = "tablet 1024x768", w = 1024, h = 768, insets = { left = 0, top = 58, right = 0, bottom = 20 } },
	{ name = "laptop 1280x720", w = 1280, h = 720, insets = { left = 0, top = 58, right = 0, bottom = 0 } },
	{ name = "desktop 1920x1080", w = 1920, h = 1080, insets = { left = 0, top = 58, right = 0, bottom = 0 } },
}

local CASES = {}
for _, screen in SCREENS do
	table.insert(CASES, { screen = screen, wanted = 1 })
	table.insert(CASES, { screen = screen, wanted = 1.5 })
end

local function overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function inside(inner: Rect, outer: Rect): boolean
	return inner.x >= outer.x
		and inner.y >= outer.y
		and inner.x + inner.w <= outer.x + outer.w
		and inner.y + inner.h <= outer.y + outer.h
end

return function(T)
	local rules = HudLayout.Rules

	-- P8d: every check again with the largest Text Size setting (the layout gives as much room as fits).
	for _, case in CASES do
		local screen, wanted = case.screen, case.wanted
		local layout = HudLayout.compute(screen.w, screen.h, screen.insets, 2, 1, wanted)
		local tag = if wanted == 1 then screen.name else `{screen.name} at text size {wanted}`
		local safe = {
			x = screen.insets.left,
			y = screen.insets.top,
			w = screen.w - screen.insets.left - screen.insets.right,
			h = screen.h - screen.insets.top - screen.insets.bottom,
		}
		local regions = {
			topBar = layout.topBar,
			party = layout.party,
			enemy = layout.enemy,
			hint = layout.hint,
			hand = layout.hand,
			pass = layout.pass,
		}

		T.test(`{tag}: everything inside the safe area`, function()
			for name, r in regions do
				T.truthy(inside(r, safe), name)
			end
		end)

		T.test(`{tag}: HUD regions never overlap`, function()
			for nameA, a in regions do
				for nameB, b in regions do
					if nameA < nameB then
						T.truthy(not overlaps(a, b), `{nameA} / {nameB}`)
					end
				end
			end
		end)

		T.test(`{tag}: the fighter details panel has room and leaves the cards free`, function()
			local inspect = layout.inspect
			T.truthy(inside(inspect, safe), "inside")
			T.truthy(inspect.w >= rules.MinPanelWidth, `wide enough ({inspect.w})`)
			-- Bigger screens keep it clear of everything; phones show it over the top while a card is held.
			for name, r in regions do
				if not layout.compact or name == "hand" or name == "pass" then
					T.truthy(not overlaps(inspect, r), name)
				end
			end
		end)

		T.test(`{tag}: a picked card grows in its own shape, with room for its words, clear of the panels`, function()
			-- P8f: the grown card is a SpellCard: its effect panel (about a fifth of its height) holds the busiest
			-- spell's rows at least two to a line, each line 16 px or more (numbers about 11 px).
			local h = layout.zoomHeight
			local worst, busiest = 0, ""
			for _, spell in SpellConfig.All do
				local n = #SpellDetails.rows(spell)
				if n > worst then
					worst, busiest = n, spell.id
				end
			end
			local line = h * 0.2 / math.ceil(worst / 2)
			T.truthy(line >= 16, `{busiest}: {worst} rows, {line} px a line on a {h} px card`)
			for i, card in layout.cards do
				local zoom = HudLayout.zoomRect(layout, i)
				T.truthy(inside(zoom, safe), `card {i} inside`)
				T.truthy(zoom.w > card.w and zoom.h > card.h, `card {i} grows ({zoom.w}x{zoom.h})`)
				-- P10l (iOS playtest): on phones it no longer covers the fight.
				T.truthy(
					not layout.compact or zoom.h <= screen.h * HudLayout.Rules.ZoomPhoneMaxShare,
					`card {i}: {zoom.h} px tall on a {screen.h} px phone`
				)
				-- P8f: grown cards take the standard card's portrait shape (phones' resting cards are square).
				local shape = if layout.compact then HudLayout.Rules.CardAspect else card.w / card.h
				T.truthy(math.abs(zoom.w / zoom.h - shape) < 0.02, `card {i} grows in the card's shape`)
				T.equal(zoom.y + zoom.h, card.y + card.h, `card {i} stands on the hand`)
				-- Over its own slot, unless that would cover a side panel (then it slides toward the middle).
				T.truthy(overlaps(zoom, layout.hand), `card {i} grows over the hand`)
				for _, name in { "topBar", "party", "enemy", "pass" } do
					T.truthy(not overlaps(zoom, regions[name]), `card {i} / {name}`)
				end
				T.truthy(not overlaps(zoom, layout.logToggle), `card {i} / log toggle`)
			end
		end)

		T.test(`{tag}: five cards fit, separate and big enough to tap`, function()
			T.equal(#layout.cards, rules.MaxHandCards, "card count")
			for i, card in layout.cards do
				T.truthy(inside(card, layout.hand), `card {i} in hand`)
				T.truthy(card.w >= rules.MinCardWidth and card.h >= rules.MinTouchTarget, `card {i} size`)
				if i > 1 then
					T.truthy(not overlaps(card, layout.cards[i - 1]), `card {i} overlap`)
				end
			end
		end)

		T.test(`{tag}: the log toggle is a full touch target; the open log stays clear of the cards`, function()
			local toggle, panel = layout.logToggle, layout.logPanel
			T.truthy(toggle.w >= rules.MinTouchTarget and toggle.h >= rules.MinTouchTarget, "toggle size")
			T.truthy(inside(toggle, safe) and inside(panel, safe), "inside")
			for name, r in regions do
				if name ~= "topBar" then
					T.truthy(not overlaps(toggle, r), `toggle / {name}`)
				end
				if not layout.compact or name == "hand" or name == "pass" then
					T.truthy(not overlaps(panel, r), `log / {name}`)
				end
			end
			T.truthy(panel.h >= 3 * rules.MinTouchTarget, `room for lines ({panel.h})`)
		end)

		T.test(`{tag}: tap targets meet the minimum`, function()
			local targets = { layout.pass }
			for _, row in layout.partyRows do
				table.insert(targets, row)
			end
			for _, row in layout.enemyRows do
				table.insert(targets, row)
			end
			for i, r in targets do
				T.truthy(r.w >= rules.MinTouchTarget and r.h >= rules.MinTouchTarget, `target {i}`)
			end
		end)

		T.test(`{tag}: arena stays visible`, function()
			T.truthy(layout.battleView.h >= safe.h * rules.MinBattleViewShare, `battle view {layout.battleView.h}`)
		end)
	end

	T.test(
		"P8d: text room follows the Text Size setting where it fits, and never makes the panels hit the hand",
		function()
			for _, screen in SCREENS do
				for _, wanted in { 1, 1.15, 1.3, 1.5 } do
					for _, counts in { { 2, 1 }, { 2, 3 }, { 3, 2 }, { 4, 4 } } do -- P11: { 4, 4 }
						local layout =
							HudLayout.compute(screen.w, screen.h, screen.insets, counts[1], counts[2], wanted)
						local s = layout.textScale
						T.truthy(s >= 1 and s <= wanted, `{screen.name} {wanted}: {s}`)
						if s > 1 then
							for _, list in { layout.partyRows, layout.enemyRows } do
								local last = list[#list]
								T.truthy(
									last.y + last.h <= layout.hand.y,
									`{screen.name} {wanted}: rows above the hand`
								)
							end
							T.truthy(
								layout.hint.w >= rules.MinHintWidth,
								`{screen.name} {wanted}: hint {layout.hint.w}`
							)
						end
					end
				end
			end
			local desktop = HudLayout.compute(1920, 1080, { left = 0, top = 58, right = 0, bottom = 0 }, 2, 1, 1.5)
			T.equal(desktop.textScale, 1.5, "a desktop has room for the largest text")
			local row = desktop.partyRows[1]
			T.truthy(row.h >= 56 * 1.5 - 1, `rows grow ({row.h})`)
		end
	)

	-- ALL11 phone test: on a Galaxy A06 card names broke mid-word and health/status text was clipped.
	for _, screen in SCREENS do
		local layout = HudLayout.compute(screen.w, screen.h, screen.insets, 2, 1)
		if layout.compact then
			T.test(`{screen.name}: card names, health and status have room on a phone`, function()
				for i, card in layout.cards do
					T.truthy(card.w - 12 >= rules.MinCardNameWidth, `card {i} name width {card.w - 12}`)
					T.truthy(card.h - 40 >= 3 * rules.MinTextSize, `card {i} name lines`)
				end
				for i, row in layout.partyRows do
					T.truthy(row.w >= rules.MinPanelWidth and row.h >= rules.CompactRowHeight, `party row {i}`)
				end
				T.truthy(layout.hint.w >= 240, `hint width {layout.hint.w}`)
			end)
		end
	end

	-- P17: four a side: no two regions overlap (rows, hand, Pass, deck counter, Wand / Discard, hint, top bar); phones
	-- use dense rows, each with room for its two lines of text, clear of the hand and the controls; the fighter
	-- details (inspect) panel leaves the controls free.
	for _, case in CASES do
		local screen, wanted = case.screen, case.wanted
		local tag = if wanted == 1 then screen.name else `{screen.name} at text size {wanted}`
		T.test(`P17 {tag}, 4 v 4: nothing overlaps; rows fit their text`, function()
			local layout = HudLayout.compute(screen.w, screen.h, screen.insets, 4, 4, wanted)
			T.equal(layout.dense, layout.compact, "dense rows on phones only")
			local regions: { [string]: Rect } = {
				topBar = layout.topBar,
				hint = layout.hint,
				hand = layout.hand,
				pass = layout.pass,
				deck = layout.deck,
				wand = layout.wand,
			}
			for i = 1, 4 do
				regions[`party{i}`] = layout.partyRows[i]
				regions[`enemy{i}`] = layout.enemyRows[i]
			end
			for nameA, a in regions do
				for nameB, b in regions do
					if nameA < nameB then
						T.truthy(not overlaps(a, b), `{nameA} / {nameB}`)
					end
				end
			end
			for _, name in { "deck", "wand", "pass" } do
				local r = regions[name]
				T.truthy(math.min(r.w, r.h) >= rules.MinTouchTarget, `{name} is a touch target`)
				if layout.compact then
					T.truthy(not overlaps(r, layout.inspect), `{name} clear of the details panel`)
				end
			end
			local d = layout.discard
			T.truthy(
				d.x <= layout.wand.x and d.y == layout.wand.y and d.w >= 80,
				"Discard takes the Wand's place, wide"
			)
			T.truthy(not overlaps(d, layout.pass) and not overlaps(d, layout.hand), "Discard clear of Pass and cards")
			local line = math.floor(rules.DenseLine * layout.textScale)
			for i, row in layout.enemyRows do
				T.truthy(row.w >= rules.MinPanelWidth, `enemy row {i} width`)
				T.truthy(not layout.dense or row.h >= 2 * line + 4, `enemy row {i} fits two lines ({row.h})`)
			end
			local hand = layout.hand
			local mid = hand.x + hand.w / 2
			local screenMid = screen.insets.left + (screen.w - screen.insets.left - screen.insets.right) / 2
			local flush = hand.x + hand.w >= layout.pass.x - 12 -- as near the middle as the controls allow
			T.truthy(math.abs(mid - screenMid) <= 1 or flush, "the hand is centred, or as near as it can be")
		end)
	end

	T.test("phones use the compact layout, bigger screens do not", function()
		T.equal(HudLayout.compute(667, 375, { left = 0, top = 58, right = 0, bottom = 0 }).compact, true)
		T.equal(HudLayout.compute(1920, 1080, { left = 0, top = 58, right = 0, bottom = 0 }).compact, false)
	end)
end
