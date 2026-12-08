--!strict
-- Each school's casting rune (A29). Owner: A.
-- Before a spell takes effect, the caster draws their school's rune in the air in one stroke; the client draws it
-- (src/client/Presentation/RuneCasting.luau) and EffectPlan gives it time. Pure data, tested outside Roblox.
--
-- Points run from -1 to 1 on both axes, as the caster sees the rune: x to their right, y up. Players are watched
-- from behind, so the rune reads the same way on screen. Shapes are our own, one per school.

local SpellConfig = require("../Spells/SpellConfig")

export type Point = { x: number, y: number }
export type Rune = { name: string, points: { Point } }

local function stroke(name: string, coords: { { number } }): Rune
	local points = {}
	for _, c in coords do
		table.insert(points, table.freeze({ x = c[1], y = c[2] }))
	end
	return table.freeze({ name = name, points = table.freeze(points) })
end

local Runes = {}

-- stylua: ignore
Runes.BySchool = table.freeze({
	-- A flame: around the outline from the base, up to the tip and back down, then a flick up the middle.
	Ember = stroke("Flame", {
		{ 0, -0.85 }, { -0.45, -0.7 }, { -0.65, -0.3 }, { -0.55, 0.15 }, { -0.3, 0.5 }, { -0.05, 0.95 },
		{ 0.15, 0.55 }, { 0.45, 0.3 }, { 0.6, -0.15 }, { 0.5, -0.6 }, { 0.2, -0.82 }, { 0, -0.85 },
		{ -0.15, -0.45 }, { -0.05, -0.05 }, { 0.15, 0.2 },
	}),
	-- A crystal: a tall diamond, then a bar across its middle.
	Glacier = stroke("Crystal", {
		{ -0.55, 0 }, { 0, 1 }, { 0.55, 0 }, { 0, -1 }, { -0.55, 0 }, { 0.55, 0 },
	}),
	-- A lightning bolt: three hard zigzags down, ending in a hook.
	Tempest = stroke("Bolt", {
		{ 0.4, 1 }, { -0.35, 0.15 }, { 0.3, 0.1 }, { -0.4, -1 }, { -0.1, -0.55 },
	}),
	-- P5: a leaf: up one side from the stem to the tip, down the other, then the vein back up the middle.
	Verdant = stroke("Leaf", {
		{ 0, -1 }, { 0, -0.7 }, { -0.5, -0.35 }, { -0.6, 0.15 }, { -0.35, 0.6 }, { 0, 0.95 },
		{ 0.35, 0.6 }, { 0.6, 0.15 }, { 0.5, -0.35 }, { 0, -0.7 }, { 0, 0.75 },
	}),
	-- P6: a gust: a spiral inward from the outside, then a sweep out to the side.
	Zephyr = stroke("Gust", {
		{ -0.9, 0.3 }, { -0.4, 0.85 }, { 0.35, 0.75 }, { 0.7, 0.15 }, { 0.45, -0.4 }, { -0.1, -0.45 },
		{ -0.3, -0.05 }, { 0, 0.25 }, { 0.25, 0 }, { 0.9, -0.85 },
	}),
} :: { [SpellConfig.School]: Rune })

-- Length of the stroke in rune units (the tip moves at a steady speed along it).
function Runes.length(rune: Rune): number
	local total = 0
	for i = 2, #rune.points do
		local a, b = rune.points[i - 1], rune.points[i]
		total += math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
	end
	return total
end

-- Where the tip is after `fraction` (0 to 1) of the stroke, and how many whole segments are already drawn.
function Runes.tipAt(rune: Rune, fraction: number): (Point, number)
	local points = rune.points
	if fraction >= 1 then
		return points[#points], #points - 1
	end
	local goal = math.max(fraction, 0) * Runes.length(rune)
	local walked = 0
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local segment = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
		if walked + segment >= goal and segment > 0 then
			local k = (goal - walked) / segment
			return { x = a.x + (b.x - a.x) * k, y = a.y + (b.y - a.y) * k }, i - 2
		end
		walked += segment
	end
	return points[#points], #points - 1
end

return table.freeze(Runes)
