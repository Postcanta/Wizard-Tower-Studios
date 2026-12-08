--!strict
-- G42: every spell's initiative priority (Initiative.spellPriority), the quick and slow ones. Run: lune run tests/balance/priorities
local GameShim = require("../lib/GameShim")
GameShim.build()
local SpellConfig = require("@game/ReplicatedStorage/Shared/Spells/SpellConfig")
local Initiative = require("@game/ServerScriptService/Server/Gameplay/Initiative")
for _, list in { SpellConfig.All, SpellConfig.Enemy } do
	for _, spell in list do
		local priority = Initiative.spellPriority(spell)
		if priority ~= 0 then
			print(string.format("%+d  %-28s cost %d", priority, spell.id, spell.cost))
		end
	end
end
