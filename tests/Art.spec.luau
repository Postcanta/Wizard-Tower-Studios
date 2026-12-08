--!strict
local ArenaLayout = require("../src/shared/Art/ArenaLayout")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")
local AssetRegistry = require("../src/shared/Art/AssetRegistry")
local EffectPlan = require("../src/shared/Art/EffectPlan")
local Palette = require("../src/shared/Art/Palette")

local function channels(hex: string): (number, number, number)
	return tonumber(hex:sub(2, 3), 16) :: number,
		tonumber(hex:sub(4, 5), 16) :: number,
		tonumber(hex:sub(6, 7), 16) :: number
end

-- WCAG relative luminance and contrast ratio.
local function luminance(hex: string): number
	local r, g, b = channels(hex)
	local function linear(c: number): number
		c /= 255
		return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
end

local function contrast(a: string, b: string): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

return function(T)
	T.test("palette colors are valid hex", function()
		for name, hex in Palette.Hex do
			T.truthy(string.match(hex, "^#%x%x%x%x%x%x$"), `{name} = {hex}`)
		end
		for school, pair in Palette.Schools do
			T.truthy(Palette.Hex[pair.main] and Palette.Hex[pair.glow], `{school} colors exist`)
		end
	end)

	T.test("text is readable on panels (WCAG AA 4.5:1)", function()
		for _, text in { "Parchment", "Gold" } do
			for _, surface in { "Night", "Slate", "SlateLight" } do
				local ratio = contrast(Palette.Hex[text], Palette.Hex[surface])
				T.truthy(ratio >= 4.5, `{text} on {surface}: {ratio}`)
			end
		end
	end)

	-- P8d: every text color the battle HUD draws, on the background it draws it on (BattleHud, StatusChips).
	T.test("P8d: battle HUD text pairs are readable (WCAG AA 4.5:1)", function()
		local pairs_ = {
			{ "Parchment", "Slate" }, -- row names and health
			{ "EnemyLight", "Slate" }, -- enemy row names
			{ "Parchment", "SlateLight" }, -- status chips
			{ "Parchment", "Night" }, -- top bar, details, log, banner summary
			{ "Mist", "Night" }, -- details header line
			{ "Gold", "Night" }, -- titles, urgent timer, banner title
			{ "EnemyLight", "Night" }, -- enemy details title
			{ "Night", "Gold" }, -- cost badges, Pass, Rematch
			{ "Night", "Parchment" }, -- card names
			{ "Slate", "Parchment" }, -- card text
		}
		for _, school in Palette.Schools do
			table.insert(pairs_, { school.glow, "Night" }) -- card details titles
		end
		for _, pair in pairs_ do
			local ratio = contrast(Palette.Hex[pair[1]], Palette.Hex[pair[2]])
			T.truthy(ratio >= 4.5, `{pair[1]} on {pair[2]}: {ratio}`)
		end
	end)

	T.test("school colors stand out from the arena stone (3:1)", function()
		for school, pair in Palette.Schools do
			local ratio = contrast(Palette.Hex[pair.main], Palette.Hex.Slate)
			T.truthy(ratio >= 3, `{school} on Slate: {ratio}`)
		end
	end)

	T.test("arena slots are unique, on the floor and on opposite sides", function()
		local seen = {}
		for _, s in ArenaLayout.Slots do
			local key = `{s.team}{s.slot}`
			T.truthy(not seen[key], `unique {key}`)
			seen[key] = true
			local p = s.position
			T.truthy(math.sqrt(p.x * p.x + p.z * p.z) < ArenaLayout.FloorRadius, `{key} on floor`)
			T.truthy(math.sqrt(p.x * p.x + p.z * p.z) > ArenaLayout.RuneCircleRadius, `{key} outside rune circle`)
			if s.team == "Players" then
				T.truthy(p.z < 0, `{key} on player side`)
			else
				T.truthy(p.z > 0, `{key} on enemy side`)
			end
		end
		T.truthy(ArenaLayout.slot("Players", 2), "P2 slot")
		T.truthy(ArenaLayout.slot("Enemies", 1), "E1 slot")
		for i = 1, BattleRules.MaxEnemies do
			T.truthy(ArenaLayout.slot("Enemies", i), `E{i} slot for every enemy an encounter can bring (G24)`)
		end
		T.equal(ArenaLayout.slot("Enemies", BattleRules.MaxEnemies + 1), nil, "no more enemy slots than enemies")
	end)

	T.test("asset registry entries are unique and never carry made-up ids", function()
		local seen = {}
		for _, entry in AssetRegistry.All do
			T.truthy(not seen[entry.key], `unique {entry.key}`)
			seen[entry.key] = true
			T.truthy(#entry.note > 0, `{entry.key} note`)
			if entry.assetId ~= nil then
				T.truthy(entry.assetId > 0 and math.floor(entry.assetId) == entry.assetId, `{entry.key} id`)
				T.truthy(entry.status ~= "Needed", `{entry.key} has an id but is still Needed`)
				T.truthy(entry.source ~= nil, `{entry.key} needs a source`)
			end
		end
		T.equal(AssetRegistry.contentId("Arena"), nil, "no id yet")
		T.equal(AssetRegistry.contentId("NoSuchAsset"), nil, "unknown key")
	end)

	T.test("A21: every sound has a volume, and every sound the effects ask for is in the registry", function()
		for _, entry in AssetRegistry.All do
			if entry.kind == "Sound" then
				local volume = AssetRegistry.volume(entry.key)
				T.truthy(volume > 0 and volume <= 1, `{entry.key} volume {volume}`)
				T.truthy(entry.volume ~= nil, `{entry.key} sets its own volume`)
			else
				T.equal(entry.volume, nil, `{entry.key} is not a sound`)
			end
		end
		local wanted = { ArenaAmbience = true, SfxImpact = true, SfxShieldBreak = true }
		for _, visual in EffectPlan.Visuals do
			wanted[visual.sound] = true
		end
		for key in wanted do
			local entry = AssetRegistry.get(key)
			T.truthy(entry and entry.kind == "Sound", `{key} is a Sound entry`)
		end
	end)
end
