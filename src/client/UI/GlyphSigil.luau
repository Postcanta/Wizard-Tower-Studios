--!strict
-- P10k: a school's glyph (Glyphs, the one its wizards trace when they cast) drawn flat as UI line segments: its emblem
-- on the school selection banners, and the glyph traced over the preview wizard. Owner: U. No images needed.

local Glyphs = require("@game/ReplicatedStorage/Shared/Art/Glyphs")

export type Segment = { core: Frame, glow: Frame?, at: number }
export type Sigil = { holder: Frame, segments: { Segment } }

local GlyphSigil = {}

GlyphSigil.SegmentsPerGlyph = 40 -- about; fewer frames for small emblems would look jagged

-- One rounded line from `a` to `b` (pixels in `parent`). Also used for the preview's lightning.
function GlyphSigil.line(
	parent: Instance,
	a: Vector2,
	b: Vector2,
	thickness: number,
	color: Color3,
	transparency: number
): Frame
	local d = b - a
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	f.Size = UDim2.fromOffset(d.Magnitude + thickness, thickness)
	f.Rotation = math.deg(math.atan2(d.Y, d.X))
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency
	f.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	f.Parent = parent
	return f
end

-- Builds the glyph `size` px square in `parent` (positioned by the caller through `holder`). `glow`: a wider,
-- fainter line under the core.
function GlyphSigil.build(
	parent: Instance,
	school: string,
	size: number,
	thickness: number,
	color: Color3,
	glow: Color3?
): Sigil
	local g = Glyphs.of(school)
	local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
	local total, count = 0, 0
	for _, stroke in g.strokes do
		total += stroke.length
		count += #stroke.points
		for _, p in stroke.points do
			minX, maxX = math.min(minX, p.x), math.max(maxX, p.x)
			minY, maxY = math.min(minY, p.y), math.max(maxY, p.y)
		end
	end
	local holder = Instance.new("Frame")
	holder.Name = "Sigil"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	holder.Parent = parent
	local span = math.max(maxX - minX, maxY - minY, 1e-3)
	local scale = (size - thickness * 2) / span
	local cx, cy = (minX + maxX) / 2, (minY + maxY) / 2
	local function at(p: Glyphs.Point): Vector2
		return Vector2.new(size / 2 + (p.x - cx) * scale, size / 2 - (p.y - cy) * scale)
	end
	local every = math.max(1, math.floor(count / GlyphSigil.SegmentsPerGlyph))
	local segments: { Segment } = {}
	local done = 0
	for _, stroke in g.strokes do
		local pts = stroke.points
		local i = 1
		while i < #pts do
			local j = math.min(i + every, #pts)
			local a, b = at(pts[i]), at(pts[j])
			local under = if glow then GlyphSigil.line(holder, a, b, thickness * 2.6, glow, 0.7) else nil
			local core = GlyphSigil.line(holder, a, b, thickness, color, 0)
			table.insert(
				segments,
				{ core = core, glow = under, at = (done + stroke.lengths[j]) / math.max(total, 1e-3) }
			)
			i = j
		end
		done += stroke.length
	end
	return { holder = holder, segments = segments }
end

-- Shows the glyph drawn up to `fraction` (0 to 1) at `fade` (0 solid, 1 gone).
function GlyphSigil.reveal(s: Sigil, fraction: number, fade: number)
	for _, sg in s.segments do
		local shown = sg.at <= fraction + 1e-6
		sg.core.Visible = shown
		sg.core.BackgroundTransparency = fade
		if sg.glow then
			sg.glow.Visible = shown
			sg.glow.BackgroundTransparency = 0.7 + 0.3 * fade
		end
	end
end

function GlyphSigil.recolor(s: Sigil, color: Color3, glow: Color3?)
	for _, sg in s.segments do
		sg.core.BackgroundColor3 = color
		if sg.glow and glow then
			sg.glow.BackgroundColor3 = glow
		end
	end
end

return table.freeze(GlyphSigil)
