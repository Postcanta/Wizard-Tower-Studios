--!strict
-- P16: balance prototypes, for the balance sims only. Owner: G. Nothing in the game sets `active`, so SpellConfig and
-- BattleRules are exactly as written. A sim sets `active` (names of the patches below) BEFORE it first requires
-- SpellConfig (tests/balance/p16.luau), and SpellConfig applies the patches as it builds its spells.
-- A patch can replace a spell's fields (`spells`), add hidden spells that no deck or unlock lists (`add`), and scale
-- an enemy kind's health (`enemyHealth`, by BattleRules kind id). Any of these going into the game needs approval.

export type Patch = {
	spells: { [string]: { [string]: any } }?,
	add: { { [string]: any } }?,
	enemyHealth: { [string]: number }?,
}

local SpellExperiments = {}

SpellExperiments.active = {} :: { string }

SpellExperiments.Patches = {
	-- P16A: Verdant's own attack spells (no new spells). VerdantGuardian and VerdantEmpower were approved and are now
	-- the game's numbers (so they change nothing); VerdantBefore puts back the pre-P16 numbers, for comparison.
	VerdantBefore = {
		spells = {
			verdant_natures_touch = { empower = 20 },
			verdant_ancient_guardian = { effects = { { kind = "Damage", min = 280, max = 340 } } },
		},
	},
	VerdantTouch = { -- Nature's Touch hits harder: 160-180 -> 190-210 (+18%)
		spells = { verdant_natures_touch = { effects = { { kind = "Damage", min = 190, max = 210 } } } },
	},
	VerdantTouchSmall = { -- Nature's Touch 160-180 -> 175-195 (+9%)
		spells = { verdant_natures_touch = { effects = { { kind = "Damage", min = 175, max = 195 } } } },
	},
	VerdantEmpower30 = { -- Vitality +30% per charge on Nature's Touch (was +20%)
		spells = { verdant_natures_touch = { empower = 30 } },
	},
	VerdantEmpower = { -- Vitality pays off more: Nature's Touch +40% per charge (was +20%), so healing feeds offense
		spells = { verdant_natures_touch = { empower = 40 } },
	},
	VerdantGuardian = { -- Ancient Guardian 280-340 -> 340-400
		spells = { verdant_ancient_guardian = { effects = { { kind = "Damage", min = 340, max = 400 } } } },
	},
	VerdantGuardian3 = { -- Ancient Guardian costs 3 (was 4)
		spells = { verdant_ancient_guardian = { cost = 3 } },
	},
	-- P16B/C: encounter length.
	ColossusShorter = { enemyHealth = { stormbound_colossus = 0.85 } },
	-- P16C: the wand: a hidden 0-energy attack (no card used: see BalanceSim) of no school, so it sets off no team-up.
	WandAlways = {}, -- with Wand: the wand is in every hand, not only once out of cards
	Wand = {
		add = {
			{
				id = "wand_attack",
				school = "Wand",
				displayName = "Wand Spark",
				description = "A weak spark from the wand: 30-40 damage.",
				cost = 0,
				targeting = "SingleEnemy",
				effects = { { kind = "Damage", min = 30, max = 40 } },
			},
		},
	},
} :: { [string]: Patch }

function SpellExperiments.isActive(name: string): boolean
	return table.find(SpellExperiments.active, name) ~= nil
end

-- Enemy health multiplier for a kind id under the active patches (1 when none).
function SpellExperiments.enemyHealthScale(kindId: string?): number
	local scale = 1
	for _, name in SpellExperiments.active do
		local patch = SpellExperiments.Patches[name]
		local by = patch and patch.enemyHealth
		if by and kindId and by[kindId] then
			scale *= by[kindId]
		end
	end
	return scale
end

return SpellExperiments
