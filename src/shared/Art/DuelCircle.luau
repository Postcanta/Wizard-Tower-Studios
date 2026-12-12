--!strict
-- The dueling circle (P10h). Owner: A. A transparent floor laid over the arena's stone on each player's screen: a
-- gold eight-pointed star in gold and violet rings, an outer band of our own runes, and eight combatant seals that
-- sit on the arena's slot markers (ArenaLayout.Seals). This module is the data and the rules (sizes, texture cells,
-- how a seal looks); CircleView (client) builds and animates it. The art is rendered in Blender by
-- art/arena/duel-circle/build_circle.py; its sizes there must match these.
--
-- Seal looks:
--   * Empty: dimmed, grey, turning slowly.
--   * A player on it: lit in their school's color, the star gold.
--   * An enemy on it: the thorned ring in hostile crimson (a different ring, so it never reads as a player's).
--   * Fallen: the occupant's color, faded.
--   On top: a valid target pulses while a card is being aimed, the one being pointed at brightens, and a caster's
--   seal flares while they draw their glyph and flashes as the spell goes off.

local Palette = require("./Palette")
local SchoolConfig = require("../Spells/SchoolConfig")

export type Team = "Players" | "Enemies"
export type Occupant = { school: string?, fallen: boolean }
export type Flags = {
	target: boolean?, -- a valid target of the card being aimed
	hover: boolean?, -- the target being pointed at
	cast: number?, -- casting glow from DuelCircle.castGlow (0 = none)
}
export type SealLook = {
	ring: "Player" | "Enemy", -- which ring art
	color: string, -- hex: the ring and glow tint
	star: string, -- hex: the star's tint
	alpha: number, -- 0..1, the whole seal's opacity
	glow: number, -- 0..1.6, the halo's strength
	spin: number, -- degrees per second the ring turns (sign = direction)
	pulse: number, -- 0..1, how much the halo breathes
	pulseRate: number, -- breaths per second
	scale: number, -- the seal's size (1 = its rim at ArenaLayout.SealRadius)
}

local DuelCircle = {}

-- Sizes in studs (build_circle.py BASE_HALF and SEAL_HALF).
DuelCircle.ArtHalf = 23.2 -- from the Center to the edge of the floor art's square (21.75 * 16 / 15)
DuelCircle.SealHalf = 3.4 -- from a seal's center to the edge of its art

-- Heights above the floor of each layer's surface: runes under the base (its gems sit on the band), seals on top.
DuelCircle.Lift = table.freeze({ runes = 0.02, base = 0.035, seals = 0.05 })

-- The textures (AssetRegistry keys) and the cells of the seal sheet (pixels, 1024 x 1024).
DuelCircle.Textures = table.freeze({ base = "DuelCircleBase", runes = "DuelCircleRunes", seals = "DuelSeals" })
DuelCircle.SealCells = table.freeze({
	Player = table.freeze({ x = 0, y = 0 }),
	Enemy = table.freeze({ x = 512, y = 0 }),
	star = table.freeze({ x = 0, y = 512 }),
	glow = table.freeze({ x = 512, y = 512 }),
})
DuelCircle.CellSize = 512

-- Colors (hex).
DuelCircle.Colors = table.freeze({
	empty = "#6F7596",
	emptyStar = "#8C93B8",
	hostile = "#E8455F", -- brighter than Palette.Enemy so it glows; the thorned ring tells it apart from Ember
	hostileStar = "#FFB08A",
	star = "#FFE3A0", -- the gold the occupied stars lean to
	ally = Palette.Hex.Gold, -- a player whose school isn't known yet
})

-- The floor: how bright it rests outside a battle, and how the rune band turns.
DuelCircle.Floor = table.freeze({
	idleAlpha = 0.7, -- outside a battle
	runeSpin = 2.5, -- degrees per second, at rest
	entrySpin = 70, -- extra degrees per second as a battle opens, dying away
	entrySeconds = 0.9, -- the floor brightens and the band spins up over this
	sealStagger = 0.1, -- seconds between seals lighting as a battle opens
	smoothing = 6, -- per second: how fast a seal eases to a new look
})

local function hexToRgb(hex: string): (number, number, number)
	return tonumber(string.sub(hex, 2, 3), 16) :: number,
		tonumber(string.sub(hex, 4, 5), 16) :: number,
		tonumber(string.sub(hex, 6, 7), 16) :: number
end

-- Hex color between a and b (k = 0: a, 1: b).
function DuelCircle.mix(a: string, b: string, k: number): string
	local r1, g1, b1 = hexToRgb(a)
	local r2, g2, b2 = hexToRgb(b)
	local function m(x: number, y: number): number
		return math.clamp(math.floor(x + (y - x) * k + 0.5), 0, 255)
	end
	return string.format("#%02X%02X%02X", m(r1, r2), m(g1, g2), m(b1, b2))
end

-- A school's color, or the ally gold when it isn't known.
function DuelCircle.schoolColor(school: string?): string
	local config = school and SchoolConfig.ById[school :: any]
	return if config then config.color else DuelCircle.Colors.ally
end

-- How a seal looks: its team, who stands on it (nil: nobody) and what is happening to them.
function DuelCircle.look(team: Team, occupant: Occupant?, flags: Flags?): SealLook
	local c = DuelCircle.Colors
	local ring: "Player" | "Enemy" = if team == "Players" then "Player" else "Enemy"
	local look: SealLook
	if not occupant then
		look = {
			ring = ring,
			color = c.empty,
			star = c.emptyStar,
			alpha = 0.4,
			glow = 0.12,
			spin = if team == "Players" then 3 else -3,
			pulse = 0,
			pulseRate = 0,
			scale = 1,
		}
	elseif team == "Players" then
		local color = DuelCircle.schoolColor(occupant.school)
		look = {
			ring = ring,
			color = color,
			star = DuelCircle.mix(color, c.star, 0.6),
			alpha = 1,
			glow = 0.75,
			spin = 9,
			pulse = 0.12,
			pulseRate = 0.35,
			scale = 1,
		}
	else
		look = {
			ring = ring,
			color = c.hostile,
			star = c.hostileStar,
			alpha = 1,
			glow = 0.85,
			spin = -7,
			pulse = 0.18,
			pulseRate = 0.5,
			scale = 1,
		}
	end
	if occupant and occupant.fallen then
		look.color = DuelCircle.mix(look.color, c.empty, 0.5)
		look.star = DuelCircle.mix(look.star, c.emptyStar, 0.5)
		look.alpha = 0.5
		look.glow = 0.15
		look.spin *= 0.25
		look.pulse = 0
	end
	local f = flags or {}
	if occupant and not occupant.fallen then
		if f.target then
			look.glow = math.max(look.glow, 0.9)
			look.pulse = 0.55
			look.pulseRate = 1.3
		end
		if f.hover then
			look.glow = 1.1
			look.scale = 1.05
		end
		local cast = f.cast or 0
		if cast > 0 then
			look.glow = math.min(look.glow + 0.5 * cast, 1.6)
			look.spin *= 1 + 3 * math.min(cast, 1)
			look.scale = math.max(look.scale, 1 + 0.06 * math.min(cast, 1))
		end
	end
	return look
end

-- The casting glow of a caster's seal `t` seconds after their Rune cue starts: rises as they raise the wand, holds
-- while they draw, then flashes as the spell goes off (1.6) and dies away. 0 before and after.
function DuelCircle.castGlow(t: number, drawSeconds: number): number
	if t < 0 then
		return 0
	end
	if t < drawSeconds then
		return math.min(1, t / 0.25)
	end
	local after = t - drawSeconds
	return math.max(0, 1.6 * (1 - after / 0.6))
end

return table.freeze(DuelCircle)
