--!strict
-- A spell's casting priority for initiative (G42). Shared so the server orders actions and the client labels cards with
-- the same rule. Owner: G. See BattleRules.Initiative and src/server/Gameplay/Initiative.luau.

local BattleRules = require("./BattleRules")
local SpellConfig = require("./SpellConfig")

local SpellSpeed = {}

-- Defensive spells and interrupts.
local QUICK: { [string]: boolean } = {
	Shield = true,
	Heal = true,
	Cleanse = true,
	Interrupt = true,
	Taunt = true,
	Reflect = true,
	Evade = true, -- P6
	Deflect = true, -- P6
	Focus = true, -- P14
}

-- Its own `priority`, else Quick for defensive spells and interrupts, Slow for powerful spells (cost SlowCost or
-- more) and charged attacks, 0 for the rest.
function SpellSpeed.of(spell: SpellConfig.Spell): number
	if spell.priority then
		return spell.priority
	end
	for _, effect in spell.effects do
		if QUICK[effect.kind] then
			return BattleRules.Initiative.Quick
		end
	end
	if spell.charge or spell.cost >= BattleRules.Initiative.SlowCost then
		return BattleRules.Initiative.Slow
	end
	return 0
end

-- "Fast", "Slow" or nil, for cards and logs.
function SpellSpeed.label(spell: SpellConfig.Spell): string?
	local speed = SpellSpeed.of(spell)
	return if speed > 0 then "Fast" elseif speed < 0 then "Slow" else nil
end

return table.freeze(SpellSpeed)
