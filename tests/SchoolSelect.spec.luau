--!strict
-- P10k: the school selection screen: each school's identity and its ratings agree with its spells, the layout fits
-- every screen (and a sixth school), and previewing is separate from choosing.
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressHub = require("@game/ServerScriptService/Server/Progress/ProgressHub")
local SchoolConfig = require("@game/ReplicatedStorage/Shared/Spells/SchoolConfig")
local SchoolProfile = require("@game/ReplicatedStorage/Shared/Progression/SchoolProfile")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local StatusIcons = require("@game/ReplicatedStorage/Shared/Art/StatusIcons")
local ProgressState = require("../src/client/UI/ProgressState")
local SchoolLayout = require("../src/client/UI/SchoolLayout")

type Rect = SchoolLayout.Rect

local function overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return function(T)
	T.test("P10k: every school has its identity, three traits with icons and three of its own spells", function()
		local expected = {
			Ember = { "Destruction", "Damage" },
			Glacier = { "Protection", "Defense" },
			Tempest = { "Power", "Damage" },
			Verdant = { "Restoration", "Support" },
			Zephyr = { "Control", "Control" },
		}
		for _, entry in SchoolConfig.All do
			local want = expected[entry.id]
			if want then
				T.equal(entry.archetype, want[1], `{entry.id} role`)
				T.equal(entry.focus, want[2], `{entry.id} focus`)
			end
			T.truthy(#entry.element > 0 and #entry.description <= 100, `{entry.id}: element, and a short line`)
			T.equal(#entry.traits, 3, `{entry.id}: three traits`)
			for _, trait in entry.traits do
				local known = StatusIcons.cell(trait.icon) ~= nil or StatusIcons.cardCell(trait.icon) ~= nil
				T.truthy(known and #trait.label <= 18, `{entry.id}: {trait.label} has an icon and a short label`)
			end
			local showcase = SchoolProfile.showcase(entry.id)
			T.equal(#showcase, 3, `{entry.id}: three cards`)
			local seen = {}
			for _, id in showcase do
				local spell = SpellConfig.get(id)
				T.truthy(spell ~= nil and spell.school == entry.id and not seen[id], `{entry.id}: {id} is its own`)
				seen[id] = true
			end
		end
		-- Tempest's "area attacks" is shown by one of its cards.
		local area = false
		for _, id in SchoolProfile.showcase("Tempest") do
			area = area or (SpellConfig.get(id) :: any).targeting == "AllEnemies"
		end
		T.truthy(area, "a Tempest card hits every enemy")
		T.equal(#SchoolProfile.showcase("Arcane"), 0, "an unknown school shows no cards")
	end)

	T.test("P10k: ratings come from the spells and agree with each school's role", function()
		-- Every effect a player spell uses has a role, so a new effect isn't silently left out.
		for _, spell in SpellConfig.All do
			if SchoolConfig.ById[spell.school] then
				for _, effect in spell.effects do
					T.truthy(SchoolProfile.RoleOf[effect.kind] ~= nil, `{effect.kind} ({spell.id}) has a role`)
				end
			end
		end
		local best = { Damage = 0, Defense = 0, Support = 0, Control = 0 }
		for _, entry in SchoolConfig.All do
			local ratings = SchoolProfile.ratings(entry.id)
			for _, role in SchoolProfile.Roles do
				T.truthy(ratings[role] >= 0 and ratings[role] <= SchoolProfile.MaxRating, `{entry.id} {role} in range`)
				best[role] = math.max(best[role], ratings[role])
			end
			T.truthy(ratings[entry.focus] >= 4, `{entry.id} rates high in {entry.focus} ({ratings[entry.focus]})`)
		end
		for role, n in best do
			T.equal(n, SchoolProfile.MaxRating, `some school leads {role}`)
		end
		T.equal(SchoolProfile.ratings("Ember").Defense, 0, "Ember has no defensive spells: 0")
		local rows = SchoolProfile.unlockRows("Ember")
		T.truthy(#rows >= 8, "Ember's unlock list")
		for i, row in rows do
			T.truthy(row.level <= row.others, `{row.name}: never later for Ember`)
			if i > 1 then
				T.truthy(rows[i - 1].level <= row.level, "soonest first")
			end
		end
	end)

	T.test("P10k: the layout fits desktop, tablet and phone screens, and a sixth school", function()
		local screens = {
			{ 1920, 1080 },
			{ 1366, 768 },
			{ 1280, 720 },
			{ 1024, 768 },
			{ 844, 390 },
			{ 667, 375 },
			{ 2560, 1440 },
		}
		for _, n in { #SchoolConfig.Ids, 6 } do
			for _, s in screens do
				local key = `{s[1]}x{s[2]}, {n} schools`
				-- The panel: 94% of the screen below Roblox's top bar, capped, inside its padding.
				local w = math.min(s[1] * 0.94, SchoolLayout.MaxPanel.w) - 24
				local h = math.min((s[2] - 36) * 0.94, SchoolLayout.MaxPanel.h) - 20
				local L = SchoolLayout.compute(w, h, n)
				T.equal(L.compact, s[2] < 600, `{key}: compact on phones only`)
				local all: { Rect } = { L.preview, L.name, L.line, L.description, L.later, L.explore, L.choose }
				for _, list in { L.banners, L.traits, L.ratings, L.cards } do
					for _, r in list do
						table.insert(all, r)
					end
				end
				for _, r in all do
					T.truthy(r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 1 and r.y + r.h <= h + 1, `{key}: on the panel`)
				end
				T.equal(#L.banners, n, `{key}: a banner per school`)
				for i = 2, n do
					T.truthy(not overlaps(L.banners[i - 1], L.banners[i]), `{key}: banners apart`)
				end
				local column = { L.name, L.line, L.description, L.traits[1], L.ratings[1], L.ratings[3], L.cards[1] }
				for i = 2, #column do
					T.truthy(not overlaps(column[i - 1], column[i]), `{key}: details stacked ({i})`)
					T.truthy(not overlaps(L.preview, column[i]), `{key}: details beside the preview`)
				end
				T.truthy(not overlaps(L.explore, L.choose) and not overlaps(L.later, L.explore), `{key}: buttons apart`)
				for _, b in { L.later, L.explore, L.choose } do
					T.truthy(b.h >= 40 and not overlaps(b, L.cards[1]), `{key}: buttons big enough, under the cards`)
				end
				T.truthy(L.cards[1].h >= 60 and L.preview.w >= 140, `{key}: cards and preview big enough`)
				T.truthy(L.text.small >= 12 and L.text.body >= 13, `{key}: text readable`)
			end
		end
	end)

	T.test("P10k: pointing previews, picking selects, only the confirm step chooses", function()
		local s = ProgressState.new()
		local data = Profile.new(0)
		ProgressState.applyUpdate(s, { protocolVersion = 1, seq = 1, view = ProgressHub.view(data) } :: any, 0)
		T.equal(ProgressState.previewSchool(s), SchoolConfig.Ids[1], "the first school until one is picked")
		ProgressState.hoverSchool(s, "Tempest")
		T.equal(ProgressState.previewSchool(s), "Tempest", "pointing previews")
		T.equal(s.picker.choice, nil, "but picks nothing")
		ProgressState.askToConfirm(s)
		T.truthy(not s.picker.confirming, "nothing to confirm yet")
		ProgressState.chooseSchoolCard(s, "Verdant")
		ProgressState.hoverSchool(s, nil)
		T.equal(ProgressState.previewSchool(s), "Verdant", "the picked school shows")
		ProgressState.hoverSchool(s, "Shadow")
		T.equal(s.picker.hover, nil, "not a school")
		ProgressState.exploreSpells(s, true)
		T.truthy(s.picker.exploring, "spell list open")
		ProgressState.askToConfirm(s)
		T.truthy(s.picker.confirming and not s.picker.exploring, "the confirm step replaces the list")
		ProgressState.cancelConfirm(s)
		T.truthy(not s.picker.confirming and s.view.school == nil, "back: nothing chosen")
		ProgressState.askToConfirm(s)
		local request = ProgressState.confirmSchool(s, 1) :: any
		T.equal(request and request.school, "Verdant", "confirm sends the picked school")
		ProgressState.decideLater(s)
		T.truthy(not s.picker.open and not s.picker.confirming, "decide later closes it all")
	end)
end
