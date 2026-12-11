--!strict
-- Casting glyphs (P10f; replaces the A29 one-stroke runes). Owner: A.
-- Before a spell goes off, the caster draws their school's glyph in the air with the tip of their wand: they raise
-- the wand (anticipation), trace the glyph stroke by stroke (lifting the wand between strokes), hold the finished
-- glyph a moment (completion), thrust through it (release: the spell goes off) and settle (recovery). EffectPlan
-- gives the cast its time from `phases`; the client (GlyphCasting.luau) draws the glyph and moves the caster's arm
-- along the same route, so the line always comes off the wand tip. Pure data and maths, tested outside Roblox.
--
-- Shapes are our own (after the user's casting storyboard, 2026-12-11). Points run from -1 to 1, as the glyph is
-- seen from in front of the caster (the battle camera's caster shot is a front three-quarter): x to the viewer's
-- right, y up. Each stroke is a spline through its points; a point marked `true` is a sharp corner.

local SpellConfig = require("../Spells/SpellConfig")

export type Point = { x: number, y: number }
export type Ease = "Linear" | "InOut" | "Out"
-- How a school moves the wand: `tempo` scales the trace time, `ease` shapes each move between corners, `hold` is
-- the pause at each sharp corner (seconds), `lift` the pause to move the wand between strokes (seconds per unit).
export type Style = { tempo: number, ease: Ease, hold: number, lift: number }
export type Stroke = {
	points: { Point }, -- evenly spaced along the curve (Glyphs.Spacing apart)
	lengths: { number }, -- distance along the stroke at each point
	length: number,
	corners: { number }, -- distances of its sharp corners (not its ends)
	speed: number, -- this stroke's speed against the glyph's others (sharp flame strokes are quicker)
}
export type Glyph = { name: string, school: string, strokes: { Stroke }, style: Style }
export type Phases = {
	anticipation: number,
	trace: number,
	completion: number,
	release: number,
	recovery: number,
	draw: number, -- anticipation + trace + completion: when the spell goes off
}
-- One step of the wand's route through the trace: drawing part of a stroke, holding still, or moving between strokes.
export type Move = {
	kind: "Draw" | "Hold" | "Lift",
	stroke: number,
	from: number, -- Draw: distance along the stroke where the move starts
	to: number, -- Draw: where it ends
	seconds: number,
	start: number, -- seconds into the trace
}
-- Where the wand is at a moment of the trace.
export type Tip = {
	point: Point,
	stroke: number, -- the stroke being drawn (or lifted to)
	drawn: number, -- how far along that stroke is drawn
	lifting: boolean, -- between strokes: nothing is being drawn
	lift: number, -- how far through the lift (0 to 1); the wand pulls back off the glyph mid-way
}
-- Where a team's glyph hangs from the caster's aim point (studs, in the caster's frame) and its half-size at tier 1.
export type Place = { right: number, up: number, forward: number, size: number }

local Glyphs = {}

-- Players draw at arm's length in front of the wand shoulder (GlyphCasting fits it to each rig's reach; these are a
-- standard R15's); enemies (no arms: the tip floats) a little bigger, further out. The camera frames the glyph from
-- the same numbers.
Glyphs.Place = table.freeze({
	-- (P10g: framed at tier 3 this still covers the bigger glyph; a bigger sphere put P2 back in P1's phone shot.)
	Players = table.freeze({ right = 1.1, up = 1, forward = 1.3, size = 1.65 }),
	Enemies = table.freeze({ right = 0, up = 1, forward = 3, size = 1.5 }),
} :: { [string]: Place })

Glyphs.Spacing = 0.04 -- glyph units between sampled points (about 0.05 studs on a basic glyph): a smooth line

-- Power tiers: 1 basic, 2 intermediate, 3 advanced, 4 boss-level (charged enemy attacks). Same glyph, bigger and
-- slower to draw as the tier rises.
Glyphs.Scale = table.freeze({ 1, 1.08, 1.16, 1.32 }) -- of the glyph's size
-- stylua: ignore
Glyphs.TierPhases = table.freeze({
	-- P10g: the user set it: a basic spell goes off 2.5 s into its cast (the first cut was 0.85); stronger ones a
	-- little later (2.6, 2.75, 2.9 s).
	table.freeze({ anticipation = 0.4, trace = 1.7, completion = 0.4, release = 0.3, recovery = 0.55 }),
	table.freeze({ anticipation = 0.42, trace = 1.76, completion = 0.42, release = 0.31, recovery = 0.56 }),
	table.freeze({ anticipation = 0.44, trace = 1.87, completion = 0.44, release = 0.32, recovery = 0.58 }),
	table.freeze({ anticipation = 0.46, trace = 1.98, completion = 0.46, release = 0.34, recovery = 0.6 }),
})

local function catmull(p0: Point, p1: Point, p2: Point, p3: Point, t: number): Point
	-- Centripetal-ish Catmull-Rom (uniform form; points are hand-placed evenly enough).
	local t2, t3 = t * t, t * t * t
	local function axis(a: number, b: number, c: number, d: number): number
		return 0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
	end
	return { x = axis(p0.x, p1.x, p2.x, p3.x), y = axis(p0.y, p1.y, p2.y, p3.y) }
end

local function dist(a: Point, b: Point): number
	return math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
end

-- A stroke from its key points: smooth through the points, sharp at corners, resampled evenly.
local function build(keys: { { any } }, speed: number?): Stroke
	local points: { Point } = {}
	local sharp: { boolean } = {}
	for _, k in keys do
		table.insert(points, { x = k[1], y = k[2] })
		table.insert(sharp, k[3] == true)
	end
	-- Runs of smooth curve between corners (and the ends).
	local dense: { Point } = { points[1] }
	local cornerAt: { number } = {} -- index into `dense` of each corner
	local runStart = 1
	for i = 2, #points do
		if sharp[i] or i == #points then
			for j = runStart, i - 1 do
				local p0 = if j > runStart then points[j - 1] else points[j]
				local p3 = if j + 1 < i then points[j + 2] else points[i]
				for step = 1, 12 do
					table.insert(dense, catmull(p0, points[j], points[j + 1], p3, step / 12))
				end
			end
			if i < #points then
				table.insert(cornerAt, #dense)
			end
			runStart = i
		end
	end
	-- Even resampling, keeping track of where the corners land.
	local cum = { 0 }
	for i = 2, #dense do
		cum[i] = cum[i - 1] + dist(dense[i - 1], dense[i])
	end
	local total = cum[#dense]
	local out: { Point } = {}
	local lengths: { number } = {}
	local n = math.max(math.ceil(total / Glyphs.Spacing), 1)
	local j = 1
	for s = 0, n do
		local goal = total * s / n
		while j < #dense - 1 and cum[j + 1] < goal do
			j += 1
		end
		local span = cum[j + 1] - cum[j]
		local k = if span > 0 then (goal - cum[j]) / span else 0
		local a, b = dense[j], dense[j + 1]
		table.insert(out, table.freeze({ x = a.x + (b.x - a.x) * k, y = a.y + (b.y - a.y) * k }))
		table.insert(lengths, goal)
	end
	local corners = {}
	for _, index in cornerAt do
		table.insert(corners, cum[index])
	end
	return table.freeze({
		points = table.freeze(out),
		lengths = table.freeze(lengths),
		length = total,
		corners = table.freeze(corners),
		speed = speed or 1,
	})
end

local function glyph(name: string, school: string, style: Style, strokes: { Stroke }): Glyph
	return table.freeze({ name = name, school = school, style = table.freeze(style), strokes = table.freeze(strokes) })
end

-- stylua: ignore
Glyphs.BySchool = table.freeze({
	-- A flame round an inward spiral. A sweeping circle round the bowl curling into the spiral, then the wand lifts
	-- and strikes up the flame's tongues and down its right side. Aggressive: quick, eased hard into each move.
	Ember = glyph("Spiral Flame", "Ember", { tempo = 1, ease = "InOut", hold = 0.02, lift = 0.07 }, {
		build({ { 0.48, -0.3 }, { 0.32, -0.72 }, { -0.12, -0.86 }, { -0.52, -0.55 }, { -0.5, -0.08 },
			{ -0.16, 0.14 }, { 0.14, -0.02 }, { 0.12, -0.33 }, { -0.1, -0.4 }, { -0.16, -0.2 } }),
		build({ { -0.5, -0.08, true }, { -0.4, 0.55, true }, { -0.17, 0.27, true }, { 0.04, 0.98, true },
			{ 0.32, 0.46 }, { 0.56, 0.05 }, { 0.48, -0.3 } }, 1.35),
	}),
	-- A crystal: the trunk up into a diamond, then two frost branches across it. Controlled: straight strokes, a
	-- deliberate pause at every corner.
	Glacier = glyph("Frost Crystal", "Glacier", { tempo = 1.05, ease = "InOut", hold = 0.05, lift = 0.09 }, {
		build({ { 0, -0.95, true }, { 0, 0.42, true }, { 0.24, 0.7, true }, { 0, 0.98, true }, { -0.24, 0.7, true },
			{ 0, 0.42, true } }),
		build({ { -0.72, 0.36, true }, { 0, -0.18, true }, { 0.72, 0.36, true } }),
		build({ { -0.5, -0.2, true }, { 0, -0.56, true }, { 0.5, -0.2, true } }),
	}),
	-- A lightning bolt: hard diagonals with abrupt turns, hooked at the end. Volatile: fast, each move snapped out
	-- and stopped dead.
	Tempest = glyph("Storm Bolt", "Tempest", { tempo = 0.85, ease = "Out", hold = 0.025, lift = 0.05 }, {
		build({ { 0.4, 0.98, true }, { -0.3, 0.16, true }, { 0.26, 0.12, true }, { -0.38, -0.96, true },
			{ -0.06, -0.52, true } }),
	}),
	-- A sprout: a graceful stem sweeping up, then a leaf to each side. Graceful: slow ease in and out.
	Verdant = glyph("Sprout", "Verdant", { tempo = 1.05, ease = "InOut", hold = 0.03, lift = 0.08 }, {
		build({ { 0.02, -0.95 }, { 0.1, -0.55 }, { 0.02, -0.15 }, { 0, 0.12 } }),
		build({ { 0, 0.1, true }, { -0.3, 0.52 }, { -0.82, 0.62, true }, { -0.55, 0.22 }, { 0, 0.1, true } }),
		build({ { 0, 0.1, true }, { 0.3, 0.52 }, { 0.82, 0.62, true }, { 0.55, 0.22 }, { 0, 0.1, true } }),
	}),
	-- A double wind spiral: out of the upper curl, through the middle and into the lower one, one flowing S.
	-- Effortless: a single steady stroke.
	Zephyr = glyph("Wind Spiral", "Zephyr", { tempo = 0.95, ease = "Linear", hold = 0, lift = 0.06 }, {
		build({ { -0.36, 0.44 }, { -0.24, 0.56 }, { -0.36, 0.74 }, { -0.62, 0.62 }, { -0.66, 0.28 },
			{ -0.38, 0.03 }, { 0.02, 0 }, { 0.4, -0.04 }, { 0.66, -0.3 }, { 0.6, -0.64 }, { 0.34, -0.72 },
			{ 0.2, -0.52 }, { 0.36, -0.42 } }),
	}),
} :: { [SpellConfig.School]: Glyph })

-- A school without a glyph of its own (a new SchoolConfig entry) draws a plain ring and cross until it has one.
Glyphs.Fallback = glyph("Rune", "Arcane", { tempo = 1, ease = "InOut", hold = 0.03, lift = 0.07 }, {
	build({ { 0, 0.8 }, { 0.8, 0 }, { 0, -0.8 }, { -0.8, 0 }, { 0, 0.8 } }),
	build({ { -0.5, 0.5, true }, { 0.5, -0.5, true } }),
})

function Glyphs.of(school: string?): Glyph
	return (school and (Glyphs.BySchool :: any)[school]) or Glyphs.Fallback
end

-- A spell's power tier: charged (boss) attacks are 4, the rest by energy cost (1 to 4).
function Glyphs.tierOf(spellId: string?): number
	local spell = spellId and SpellConfig.ById[spellId]
	if not spell then
		return 1
	end
	if spell.charge then
		return 4
	end
	return math.clamp(spell.cost, 1, 4)
end

-- The cast's beats in seconds for this school at this tier. Every school's spell goes off at its tier's time; a
-- school's tempo shares it out (P10g): a quick school (Tempest) draws faster and holds longer either side.
function Glyphs.phases(school: string?, tier: number): Phases
	local base = Glyphs.TierPhases[math.clamp(tier, 1, 4)]
	local draw = base.anticipation + base.trace + base.completion
	local trace = base.trace * Glyphs.of(school).style.tempo
	local holds = (draw - trace) / (base.anticipation + base.completion)
	return {
		anticipation = base.anticipation * holds,
		trace = trace,
		completion = base.completion * holds,
		release = base.release,
		recovery = base.recovery,
		draw = draw,
	}
end

local function eased(ease: Ease, k: number): number
	if ease == "InOut" then
		return k * k * (3 - 2 * k)
	elseif ease == "Out" then
		return 1 - (1 - k) ^ 3
	end
	return k
end

-- The wand's route through the trace, `seconds` long: each stroke split at its corners into eased moves, with the
-- school's pause at each corner and a lift between strokes. Pauses take at most 40% of the time.
function Glyphs.route(g: Glyph, seconds: number): { Move }
	local style = g.style
	local moves: { Move } = {}
	local fixed, weighted = 0, 0
	for i, stroke in g.strokes do
		if i > 1 then
			local a, b = g.strokes[i - 1].points, stroke.points
			fixed += style.lift * math.max(dist(a[#a], b[1]), 0.3)
		end
		fixed += style.hold * #stroke.corners
		weighted += stroke.length / stroke.speed
	end
	local pauseScale = if fixed > seconds * 0.4 then seconds * 0.4 / fixed else 1
	local drawSeconds = seconds - fixed * pauseScale
	local t = 0
	local function add(move: Move)
		move.start = t
		t += move.seconds
		table.insert(moves, move)
	end
	for i, stroke in g.strokes do
		if i > 1 then
			local a, b = g.strokes[i - 1].points, stroke.points
			local lift = style.lift * math.max(dist(a[#a], b[1]), 0.3) * pauseScale
			add({ kind = "Lift", stroke = i, from = 0, to = 0, seconds = lift, start = 0 })
		end
		local marks = table.clone(stroke.corners)
		table.insert(marks, stroke.length)
		local from = 0
		for k, mark in marks do
			local share = (mark - from) / stroke.speed / weighted
			add({ kind = "Draw", stroke = i, from = from, to = mark, seconds = drawSeconds * share, start = 0 })
			if k < #marks and style.hold > 0 then
				add({ kind = "Hold", stroke = i, from = mark, to = mark, seconds = style.hold * pauseScale, start = 0 })
			end
			from = mark
		end
	end
	return moves
end

-- The point `distance` along a stroke.
function Glyphs.pointAt(stroke: Stroke, distance: number): Point
	local points, lengths = stroke.points, stroke.lengths
	if distance <= 0 then
		return points[1]
	elseif distance >= stroke.length then
		return points[#points]
	end
	local k = math.clamp(distance / stroke.length * (#points - 1), 0, #points - 1)
	local i = math.floor(k) + 1
	local a, b = points[i], points[math.min(i + 1, #points)]
	local span = (lengths[math.min(i + 1, #lengths)] - lengths[i])
	local f = if span > 0 then (distance - lengths[i]) / span else 0
	f = math.clamp(f, 0, 1)
	return { x = a.x + (b.x - a.x) * f, y = a.y + (b.y - a.y) * f }
end

-- Where the wand tip is `t` seconds into the trace (clamped to the route).
function Glyphs.tipAt(g: Glyph, moves: { Move }, t: number): Tip
	local last = g.strokes[#g.strokes]
	for _, move in moves do
		if t < move.start + move.seconds then
			local k = if move.seconds > 0 then math.clamp((t - move.start) / move.seconds, 0, 1) else 1
			local stroke = g.strokes[move.stroke]
			if move.kind == "Lift" then
				local before = g.strokes[move.stroke - 1]
				local a, b = before.points[#before.points], stroke.points[1]
				local e = eased("InOut", k)
				return {
					point = { x = a.x + (b.x - a.x) * e, y = a.y + (b.y - a.y) * e },
					stroke = move.stroke,
					drawn = 0,
					lifting = true,
					lift = k,
				}
			end
			local d = move.from + (move.to - move.from) * eased(g.style.ease, k)
			return { point = Glyphs.pointAt(stroke, d), stroke = move.stroke, drawn = d, lifting = false, lift = 0 }
		end
	end
	return { point = last.points[#last.points], stroke = #g.strokes, drawn = last.length, lifting = false, lift = 0 }
end

-- Total length of the glyph's strokes, in glyph units.
function Glyphs.length(g: Glyph): number
	local total = 0
	for _, stroke in g.strokes do
		total += stroke.length
	end
	return total
end

return table.freeze(Glyphs)
