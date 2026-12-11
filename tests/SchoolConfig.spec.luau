--!strict
-- P4 (T33/G46): every school in the registry has everything a school needs, so adding one is a data change.
local AssetRegistry = require("../src/shared/Art/AssetRegistry")
local BattleRules = require("../src/shared/Spells/BattleRules")
local EffectPlan = require("../src/shared/Art/EffectPlan")
local Palette = require("../src/shared/Art/Palette")
local ProgressionConfig = require("../src/shared/Progression/ProgressionConfig")
local Glyphs = require("../src/shared/Art/Glyphs")
local SchoolConfig = require("../src/shared/Spells/SchoolConfig")
local SpellConfig = require("../src/shared/Spells/SpellConfig")
local BalanceSim = require("./balance/BalanceSim")

local function unlockedAt(spellId: string, school: string): number?
	local spell = SpellConfig.ById[spellId]
	local unlock = ProgressionConfig.Unlocks[spellId]
	if not spell or not unlock then
		return nil
	end
	return if spell.school == school then unlock.own else unlock.other
end

return function(T)
	T.test("P4: every school is registered once, in picker order, and the old lists read from the registry", function()
		T.truthy(#SchoolConfig.All >= 3, "at least the three slice schools")
		for i, school in SchoolConfig.All do
			T.equal(SchoolConfig.Ids[i], school.id)
			T.equal(SchoolConfig.ById[school.id], school)
			T.equal(ProgressionConfig.Schools[i], school.id, "ProgressionConfig.Schools")
			T.equal(ProgressionConfig.Titles[school.id], school.title, "title")
			T.equal(ProgressionConfig.StarterDecks[school.id], school.starterDeck, "starter deck")
		end
		T.equal(#ProgressionConfig.Schools, #SchoolConfig.All, "no extra schools")
		for _, spell in SpellConfig.All do
			T.truthy(SchoolConfig.ById[spell.school], `{spell.id}: school {spell.school} is registered`)
		end
	end)

	T.test("P4: each school has its colors, rune, sound, default look, spells and a valid starter deck", function()
		for _, school in SchoolConfig.All do
			local id = school.id
			T.truthy(#school.displayName > 0 and #school.description > 0 and #school.role > 0, `{id} text`)
			T.truthy(
				string.match(school.color, "^#%x%x%x%x%x%x$") and string.match(school.glow, "^#%x%x%x%x%x%x$"),
				`{id} hex`
			)
			T.equal(Palette.Hex[id], school.color, `{id} palette color`)
			T.equal(Palette.Hex[id .. "Glow"], school.glow, `{id} palette glow`)
			T.truthy(Palette.Schools[id], `{id} Palette.Schools`)
			T.truthy((Glyphs.BySchool :: any)[id], `{id} glyph`)
			local sound = AssetRegistry.get(school.sound)
			T.truthy(sound and sound.kind == "Sound", `{id} cast sound {school.sound}`)
			local template = AssetRegistry.get(school.attack.template)
			T.truthy(template and template.kind == "VfxTemplate", `{id} attack template {school.attack.template}`)
			-- A school resource needs its own battle rule (P5: Vitality, P6: Momentum).
			local rules = school.resource and (BattleRules :: any)[school.resource.id]
			T.truthy(
				school.resource == nil or (rules ~= nil and rules.Max == school.resource.max),
				`{id}: resource {school.resource and school.resource.id} has a rule`
			)

			-- Its own spells: at least one, each with an unlock.
			local own = 0
			for _, spell in SpellConfig.All do
				if spell.school == id then
					own += 1
					T.truthy(ProgressionConfig.Unlocks[spell.id], `{spell.id} has an unlock`)
				end
			end
			T.truthy(own >= 1, `{id} has spells`)

			-- The starter deck: unlocked at level 1 for this school, within the deck limits, with one of its own.
			local size, ownCards = 0, 0
			for spellId, copies in school.starterDeck do
				T.equal(unlockedAt(spellId, id), 1, `{id} starter {spellId} unlocked at level 1`)
				T.truthy(copies >= 1 and copies <= ProgressionConfig.Deck.MaxCopies, `{id} starter {spellId} copies`)
				size += copies
				if SpellConfig.ById[spellId] and SpellConfig.ById[spellId].school == id then
					ownCards += copies
				end
			end
			T.truthy(
				size >= ProgressionConfig.Deck.MinSize and size <= ProgressionConfig.Deck.MaxSize,
				`{id} deck size {size}`
			)
			T.truthy(ownCards >= 1, `{id} starter deck has its own spell`)
		end
	end)

	T.test("P4: a spell with no visual of its own falls back to its school's attack look", function()
		for _, school in SchoolConfig.All do
			for _, spell in SpellConfig.All do
				if spell.school == school.id then
					local visual = EffectPlan.visualOf(spell.id)
					T.truthy(visual and AssetRegistry.get(visual.template), `{spell.id} has a look`)
				end
			end
		end
		-- Check the fallback on a spell with no entry of its own, if there is one today.
		local fallback = nil
		for _, spell in SpellConfig.All do
			if not (EffectPlan.Visuals :: any)[spell.id] and not spell.looksLike then
				fallback = spell
			end
		end
		if fallback then
			local visual = EffectPlan.visualOf(fallback.id) :: any
			local school = SchoolConfig.ById[fallback.school]
			T.equal(visual.template, school.attack.template, "school template")
			T.equal(visual.sound, school.sound, "school sound")
		end
	end)

	T.test("P4: the balance bot can play every school's deck at levels 1, 5 and 10", function()
		for _, school in SchoolConfig.All do
			for _, level in { 1, 5, 10 } do
				local deck = BalanceSim.schoolDeck(school.id, level)
				local stats = BalanceSim.runParty({ deck }, 20, 7, nil, level)
				T.truthy(stats.averageRounds > 0, `{school.id} level {level} plays`)
			end
		end
	end)
end
