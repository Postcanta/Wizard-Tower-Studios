--!strict
-- P8f: how each school's spell cards look. Owner: U. One card template (client UI SpellCard) dressed per school from
-- this table: colors (hex), the metal of its trim, an ornament shape drawn on the frame and the status-sheet icon its
-- placeholder art is built around. A school missing here (a new SchoolConfig entry) still gets a card: its colors
-- come from SchoolConfig, with gold trim and the plain rune ornament. Schools differ by ornament and motif as well as
-- color, so they stay apart for color-blind players.

local SchoolConfig = require("../Spells/SchoolConfig")

export type Ornament = "Flame" | "Crystal" | "Bolt" | "Leaf" | "Wind" | "Rune"

export type Theme = {
	school: string,
	main: string, -- the school's color (SchoolConfig)
	glow: string, -- its light tint (SchoolConfig)
	deep: string, -- the card's body, top of its gradient
	dark: string, -- the card's body, bottom
	metal: string, -- trim, brackets and the name's underline
	metalDark: string, -- the shaded side of the trim
	ink: string, -- text on the school strip
	ornament: Ornament,
	motif: string?, -- StatusIcons slot drawn large on placeholder art
}

type Dress = {
	deep: string,
	dark: string,
	metal: string,
	metalDark: string,
	ink: string,
	ornament: Ornament,
	motif: string?,
}

local CardTheme = {}

-- Crimson and molten gold; ice blue and silver; violet and electric yellow; emerald, ivory and gold; turquoise and
-- silver-white.
CardTheme.Dress = table.freeze({
	Ember = {
		deep = "#5A1712",
		dark = "#1E0806",
		metal = "#F2B544",
		metalDark = "#8C4A12",
		ink = "#FFD9B0",
		ornament = "Flame",
		motif = "Burn",
	},
	Glacier = {
		deep = "#163C58",
		dark = "#081521",
		metal = "#E2ECF4",
		metalDark = "#73879C",
		ink = "#D8F4FF",
		ornament = "Crystal",
		motif = "Freeze",
	},
	Tempest = {
		deep = "#33195E",
		dark = "#10071F",
		metal = "#F6D94C",
		metalDark = "#8A6E12",
		ink = "#F1E6FF",
		ornament = "Bolt",
		motif = "Storm",
	},
	Verdant = {
		deep = "#164A2E",
		dark = "#06180E",
		metal = "#E8CC72",
		metalDark = "#7E6626",
		ink = "#F4F0DC",
		ornament = "Leaf",
		motif = "Regen",
	},
	Zephyr = {
		deep = "#14474A",
		dark = "#06191B",
		metal = "#EEF6F6",
		metalDark = "#7E9C9C",
		ink = "#E6FFFB",
		ornament = "Wind",
		motif = "Momentum",
	},
} :: { [string]: Dress })

CardTheme.Fallback = table.freeze({
	deep = "#2A2E45",
	dark = "#141626",
	metal = "#E3B341",
	metalDark = "#7A5C18",
	ink = "#F2E8D5",
	ornament = "Rune",
} :: Dress)

local cache: { [string]: Theme } = {}

function CardTheme.get(school: string): Theme
	local theme = cache[school]
	if theme then
		return theme
	end
	local entry = SchoolConfig.ById[school]
	local dress = CardTheme.Dress[school] or CardTheme.Fallback
	theme = table.freeze({
		school = school,
		main = if entry then entry.color else "#9AA0B8",
		glow = if entry then entry.glow else "#D8DCEC",
		deep = dress.deep,
		dark = dress.dark,
		metal = dress.metal,
		metalDark = dress.metalDark,
		ink = dress.ink,
		ornament = dress.ornament,
		motif = dress.motif,
	})
	cache[school] = theme
	return theme
end

-- Targets as a shape and a count, so they read without color: diamonds are enemies, circles are your side; one or
-- three; a hollow circle is a fallen ally; a ring round a dot is you alone (no spell does that yet).
export type TargetMark = {
	shape: "Diamond" | "Circle" | "Hollow" | "Ring",
	count: number,
	side: "Enemy" | "Ally",
	text: string,
	icon: string, -- P8g: its icon on the card sheet (StatusIcons.CardSlots); the shapes are drawn without it
}

CardTheme.Targets = table.freeze({
	SingleEnemy = { shape = "Diamond", count = 1, side = "Enemy", text = "1 enemy", icon = "TargetEnemy" },
	AllEnemies = { shape = "Diamond", count = 3, side = "Enemy", text = "All enemies", icon = "TargetAllEnemies" },
	SingleAlly = { shape = "Circle", count = 1, side = "Ally", text = "Ally or you", icon = "TargetAlly" },
	AllAllies = { shape = "Circle", count = 3, side = "Ally", text = "Whole team", icon = "TargetAllAllies" },
	FallenAlly = { shape = "Hollow", count = 1, side = "Ally", text = "Fallen ally", icon = "TargetAlly" }, -- no own icon
	Self = { shape = "Ring", count = 1, side = "Ally", text = "You", icon = "TargetSelf" },
} :: { [string]: TargetMark })

CardTheme.EnemyMark = "#FF8A7A"
CardTheme.AllyMark = "#9BE8B4"

return table.freeze(CardTheme)
