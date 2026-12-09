--!strict
-- A batch 6: the status icon registry. Owner: A. Every status's icon is a cell of one sheet (AssetRegistry
-- "StatusIconSheet", drawn by art/vfx/status-icons/build_icons.py from icon_spec.py): 5 columns of 200 px cells, 5
-- rows. A slot never moves once used (icon_spec.ORDER lists the same order). A batch 7 filled the last row with the
-- enemy intents (telegraph chips) and Charging; the next icons need a second sheet.

local AssetRegistry = require("./AssetRegistry")

local StatusIcons = {}

StatusIcons.Sheet = "StatusIconSheet"
StatusIcons.Cell = 200 -- px per cell on the sheet
StatusIcons.Columns = 5
StatusIcons.Size = 1000 -- the sheet is square

StatusIcons.Slots = table.freeze({
	Shield = 0,
	Burn = 1,
	Freeze = 2,
	Regen = 3,
	Charm = 4,
	Weakness = 5,
	Hasted = 6,
	Delayed = 7,
	Mark = 8,
	Reflect = 9,
	Guarded = 10,
	Storm = 11,
	Vulnerable = 12,
	Interrupt = 13,
	Taunt = 14,
	Evade = 15,
	Deflect = 16,
	Bond = 17,
	Vitality = 18,
	Momentum = 19,
	IntentAttack = 20, -- A batch 7: an enemy's plan (TelegraphArt.Icons)
	IntentWard = 21,
	IntentHeal = 22,
	IntentHex = 23,
	Charging = 24, -- also the charge wind-up's chip
} :: { [string]: number })

export type Icon = {
	image: string, -- content id of the sheet
	x: number, -- ImageRectOffset, px
	y: number,
	size: number, -- ImageRectSize, px (square)
}

-- Where a status's icon sits on the sheet (px), or nil for a status without an icon.
function StatusIcons.cell(kind: string): (number?, number?)
	local slot = StatusIcons.Slots[kind]
	if not slot then
		return nil, nil
	end
	return (slot % StatusIcons.Columns) * StatusIcons.Cell, (slot // StatusIcons.Columns) * StatusIcons.Cell
end

-- The icon to draw for a status: nil for a status without a cell, or if the sheet has no asset id (words only).
function StatusIcons.get(kind: string): Icon?
	local image = AssetRegistry.contentId(StatusIcons.Sheet)
	local x, y = StatusIcons.cell(kind)
	if not (image and x and y) then
		return nil
	end
	return { image = image, x = x, y = y, size = StatusIcons.Cell }
end

return table.freeze(StatusIcons)
