--!strict
-- Original color palette (A00). Owner: A. UI and VFX read colors from here instead of hard-coding them.
-- Look: twilight stone academy lit by spell-light. Deep indigo and slate surfaces, warm parchment text, and one
-- strong signature color per school. Colors are hex strings so the module also loads outside Roblox (tests);
-- call Palette.color(name) in game code to get a Color3.

local HEX = {
	-- Surfaces
	Night = "#141626", -- sky, deepest background
	Slate = "#2A2E45", -- arena stone, UI panels
	SlateLight = "#3D4363", -- raised panels, card backs
	Mist = "#8C93B8", -- secondary text, disabled
	Parchment = "#F2E8D5", -- primary text, card faces
	Gold = "#E3B341", -- highlights, selected card, energy

	-- Schools
	Ember = "#F2643A", -- warm orange-red
	EmberGlow = "#FFB070",
	Glacier = "#5EC8E8", -- cold cyan
	GlacierGlow = "#C8F1FF",
	Tempest = "#9A6CF0", -- electric violet
	TempestGlow = "#E0CCFF",

	-- Feedback
	Health = "#4CC26B",
	HealthLow = "#E04848",
	Shield = "#7FD4F0",
	Burn = "#FF8A3D",
	Enemy = "#B83B5E", -- enemy nameplates and target rings
}

local Palette = {}

Palette.Hex = table.freeze(HEX)

-- School name -> { main, glow } color names, for spell cards and VFX.
Palette.Schools = table.freeze({
	Ember = table.freeze({ main = "Ember", glow = "EmberGlow" }),
	Glacier = table.freeze({ main = "Glacier", glow = "GlacierGlow" }),
	Tempest = table.freeze({ main = "Tempest", glow = "TempestGlow" }),
})

-- Roblox only: returns the Color3 for a palette name.
function Palette.color(name: string): Color3
	local hex = HEX[name]
	assert(hex, `unknown palette color {name}`)
	return Color3.fromHex(hex)
end

return table.freeze(Palette)
