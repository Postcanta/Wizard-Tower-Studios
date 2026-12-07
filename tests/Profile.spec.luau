--!strict
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")
local ProgressionConfig = require("@game/ReplicatedStorage/Shared/Progression/ProgressionConfig")
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")

local Config = ProgressionConfig

local function fresh(school: string?): Profile.ProfileData
	local data = Profile.new(1000)
	if school then
		assert(Profile.chooseSchool(data, school))
	end
	return data
end

return function(T)
	T.test("progression config: every spell has an unlock, XP curve fills every level", function()
		for _, spell in SpellConfig.All do
			local unlock = Config.Unlocks[spell.id]
			T.truthy(unlock, `unlock for {spell.id}`)
			T.truthy(unlock.own >= 1 and unlock.own <= unlock.other, `own school first for {spell.id}`)
			T.truthy(unlock.other <= Config.MaxLevel, `{spell.id} reachable`)
		end
		for id in Config.Unlocks do
			T.truthy(SpellConfig.get(id), `unlock {id} is a real spell`)
		end
		T.equal(#Config.XpToNext, Config.MaxLevel - 1, "XP steps")
		for i = 2, #Config.XpToNext do
			T.truthy(Config.XpToNext[i] > Config.XpToNext[i - 1], `XP rises at {i}`)
		end
	end)

	T.test("every school's starter deck is legal at level 1", function()
		for _, school in Config.Schools do
			local data = fresh(school)
			local ok, reason = Profile.validateDeck(data, data.deck)
			T.truthy(ok, `{school}: {reason}`)
			T.truthy(#Profile.deckList(data) >= Config.Deck.MinSize, `{school} deck size`)
		end
	end)

	T.test("school can be picked once, and only a real one", function()
		local data = fresh()
		T.equal((Profile.chooseSchool(data, "Shadow")), false, "unknown school")
		T.equal((Profile.chooseSchool(data, "Ember")), true, "first pick")
		T.equal((Profile.chooseSchool(data, "Glacier")), false, "second pick")
		T.equal(data.school, "Ember", "school kept")
	end)

	T.test("XP levels up, carries over, and stops at the max level", function()
		local data = fresh("Ember")
		T.equal(Profile.addXp(data, 99), 0, "not yet")
		T.equal(Profile.addXp(data, 1 + 150 + 5), 2, "two levels at once")
		T.equal(data.level, 3, "level")
		T.equal(data.xp, 5, "carry over")
		T.equal(Profile.addXp(data, -50), 0, "negative ignored")
		T.equal(data.xp, 5, "unchanged")
		Profile.addXp(data, 1e9)
		T.equal(data.level, Config.MaxLevel, "capped")
		T.equal(data.xp, 0, "no XP banked at max")
	end)

	T.test("spells unlock by level, sooner in your own school", function()
		local data = fresh("Ember")
		T.truthy(Profile.isUnlocked(data, "ember_cinder_bolt"), "basic own")
		T.truthy(Profile.isUnlocked(data, "ember_flame_serpent"), "own signature spell at 1")
		T.truthy(not Profile.isUnlocked(data, "glacier_frost_lance"), "another school's signature spell at 1")
		T.truthy(not Profile.isUnlocked(data, "tempest_static_strike"), "other school at 1")
		data.level = 3
		T.truthy(not Profile.isUnlocked(data, "glacier_frost_lance"), "lance not until 4 for others")
		T.truthy(Profile.isUnlocked(data, "tempest_static_strike"), "static at 3")
		T.truthy(not Profile.isUnlocked(data, "tempest_thunder_drake"), "drake at 3")
		T.truthy(not Profile.isUnlocked(fresh(), "ember_cinder_bolt"), "nothing before a school")
	end)

	T.test("deck rules: size, copies, unlocks, unknown spells", function()
		local data = fresh("Glacier")
		local function check(deck: any): boolean
			return (Profile.validateDeck(data, deck))
		end
		T.truthy(check({ ember_cinder_bolt = 3, glacier_crystal_barrier = 3 }), "6 legal")
		T.truthy(not check({ ember_cinder_bolt = 3, glacier_crystal_barrier = 2 }), "too small")
		T.truthy(not check({ ember_cinder_bolt = 4, glacier_crystal_barrier = 3 }), "too many copies")
		T.truthy(check({ ember_cinder_bolt = 3, glacier_frost_lance = 3 }), "own lance at 1")
		T.truthy(not check({ ember_cinder_bolt = 3, ember_flame_serpent = 3 }), "serpent locked at 1 for Glacier")
		T.truthy(not check({ ember_cinder_bolt = 3, glacier_crystal_barrier = 3, made_up = 1 }), "unknown")
		T.truthy(not check({ ember_cinder_bolt = 2.5, glacier_crystal_barrier = 3.5 }), "fractions")
		T.truthy(not check("deck"), "not a table")
		data.level = Config.MaxLevel
		local big = {}
		for i = 1, 6 do -- the six G00 spells
			big[SpellConfig.All[i].id] = 3
		end
		T.truthy(not check(big), "18 is over the max")
		big.tempest_thunder_drake = 1
		T.truthy(check(big), "16 at max level")
		T.truthy(Profile.setDeck(data, big), "setDeck")
		T.equal(#Profile.deckList(data), 16, "deck list")
	end)

	T.test("currency: adds, caps, spends only what you have", function()
		local data = fresh("Tempest")
		Profile.addCurrency(data, 50)
		Profile.addCurrency(data, -10)
		T.equal(data.currency, 50, "after add")
		T.equal(Profile.spendCurrency(data, 60), false, "not enough")
		T.equal(Profile.spendCurrency(data, 0.5), false, "fraction")
		T.equal(Profile.spendCurrency(data, 20), true, "spend")
		T.equal(data.currency, 30, "after spend")
		Profile.addCurrency(data, 1e12)
		T.equal(data.currency, Config.Currency.Max, "cap")
	end)

	T.test("one-time rewards can only be claimed once", function()
		local data = fresh("Ember")
		T.equal(Profile.claim(data, "quest_first_lesson"), true, "first")
		T.equal(Profile.claim(data, "quest_first_lesson"), false, "second")
	end)

	T.test("migrate: new player, old shape, bad values, newer saves", function()
		local new = Profile.migrate(nil, 5)
		T.truthy(new and new.level == 1 and new.school == nil, "nil gives a new profile")

		local old = Profile.migrate({
			school = "Tempest",
			level = 4,
			xp = 10,
			currency = 99,
			deck = { tempest_static_strike = 3, ember_cinder_bolt = 3, glacier_crystal_barrier = 2 },
			claimed = { quest_a = true, quest_b = "yes" },
		}, 5)
		T.truthy(old, "version 0 loads")
		local o = old :: Profile.ProfileData
		T.equal(o.version, Profile.Version, "upgraded")
		T.equal(o.level, 4, "level kept")
		T.equal(o.currency, 99, "currency kept")
		T.equal(o.deck.tempest_static_strike, 3, "deck kept")
		T.equal(o.claimed.quest_a, true, "claim kept")
		T.equal(o.claimed.quest_b, nil, "bad claim dropped")

		local bad = Profile.migrate({
			version = 1,
			school = "Shadow",
			level = 99,
			xp = -3,
			currency = 0 / 0,
			deck = { made_up = 3 },
		}, 5) :: Profile.ProfileData
		T.equal(bad.school, nil, "bad school")
		T.equal(bad.level, Config.MaxLevel, "level clamped")
		T.equal(bad.xp, 0, "xp at max")
		T.equal(bad.currency, Config.Currency.Start, "NaN currency")
		T.equal(next(bad.deck), nil, "unknown spells dropped")

		local illegal = Profile.migrate({ school = "Ember", level = 1, deck = { ember_flame_serpent = 3 } }, 5)
		T.equal((illegal :: any).deck.ember_cinder_bolt, 3, "illegal deck reset to starter")

		local newer, reason = Profile.migrate({ version = Profile.Version + 1 }, 5)
		T.equal(newer, nil, "newer refused")
		T.truthy(reason and string.find(reason, "newer"), "reason")
		T.equal((Profile.migrate("junk", 5)), nil, "not a table")
	end)
end
