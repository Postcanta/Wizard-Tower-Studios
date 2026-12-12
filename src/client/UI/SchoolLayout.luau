--!strict
-- P10k: where everything goes on the school selection screen, for a panel `w` x `h` (pixels, inside its padding) and
-- `n` schools. Owner: U. Pure, so the tests check every screen size. Phones (compact) get smaller banners, no title,
-- near-square cards and smaller text; every button stays at least 40 px tall.

export type Rect = { x: number, y: number, w: number, h: number }
export type Layout = {
	compact: boolean,
	title: Rect?,
	banners: { Rect },
	emblem: number, -- the emblem's size on a banner
	preview: Rect,
	name: Rect,
	line: Rect, -- element and role
	description: Rect,
	traits: { Rect },
	ratings: { Rect }, -- Damage, Defense, Support, Control
	cards: { Rect },
	cardMode: "Standard" | "Compact",
	later: Rect,
	explore: Rect,
	choose: Rect,
	text: { title: number, name: number, line: number, body: number, small: number },
}

local SchoolLayout = {}

SchoolLayout.CompactBelow = { w = 760, h = 520 }
SchoolLayout.MaxPanel = { w = 1120, h = 680 }
SchoolLayout.CardAspect = { Standard = 0.72, Compact = 1 } -- width / height (HudLayout's)

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.max(0, math.floor(w)), h = math.max(0, math.floor(h)) }
end

function SchoolLayout.compute(w: number, h: number, n: number): Layout
	local compact = w < SchoolLayout.CompactBelow.w or h < SchoolLayout.CompactBelow.h
	local gap = if compact then 6 else 10
	local titleH = if compact then 0 else 30
	local bannerH = if compact then 50 else 104
	local footerH = if compact then 40 else 44
	local text = if compact
		then { title = 0, name = 20, line = 13, body = 13, small = 12 }
		else { title = 22, name = 30, line = 16, body = 16, small = 14 }

	-- Banners: one row, as wide as they fit (capped), centered.
	local bw = math.min(if compact then 150 else 190, (w - (n - 1) * gap) / n)
	local rowW = bw * n + gap * (n - 1)
	local banners = {}
	local by = titleH + (if titleH > 0 then 6 else 0)
	for i = 1, n do
		table.insert(banners, rect((w - rowW) / 2 + (i - 1) * (bw + gap), by, bw, bannerH))
	end

	-- Footer: decide later on the left; explore and choose on the right.
	local fy = h - footerH
	local later = rect(0, fy, if compact then 120 else 150, footerH)
	local choose = rect(w - (if compact then 170 else 230), fy, if compact then 170 else 230, footerH)
	local explore = rect(choose.x - gap - (if compact then 130 else 170), fy, if compact then 130 else 170, footerH)

	-- The main area: the preview on the left, the school's details on the right.
	local top = by + bannerH + gap
	local mainH = fy - gap - top
	local pw = math.floor(w * (if compact then 0.32 else 0.38))
	local preview = rect(0, top, pw, mainH)
	local ix = pw + gap + 4
	local iw = w - ix
	local y = top
	local function take(height: number): Rect
		local r = rect(ix, y, iw, height)
		y += height + (if compact then 3 else 6)
		return r
	end
	-- Phones: the name and its role share a line, and the ratings take one row, so the cards keep their size.
	local name, line
	if compact then
		local row = take(text.name + 6)
		name = rect(row.x, row.y, row.w * 0.42, row.h)
		line = rect(row.x + row.w * 0.42, row.y, row.w * 0.58, row.h)
	else
		name = take(text.name + 6)
		line = take(text.line + 4)
	end
	local description = take(text.body * 2 + 6)
	local traitsRow = take(if compact then 26 else 40)
	local ratingsRow = take(if compact then text.small + 5 else (text.small + 6) * 2)

	-- Traits: three in a row. Ratings: two columns of two.
	local traits = {}
	local tw = (iw - 2 * gap) / 3
	for i = 1, 3 do
		table.insert(traits, rect(ix + (i - 1) * (tw + gap), traitsRow.y, tw, traitsRow.h))
	end
	local ratings = {}
	local cols = if compact then 4 else 2
	local rw = (iw - gap * (cols - 1)) / cols
	local rh = ratingsRow.h / (4 / cols)
	for i = 1, 4 do
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		table.insert(ratings, rect(ix + col * (rw + gap), ratingsRow.y + row * rh, rw, rh))
	end

	-- Cards: three, as big as the rest of the column allows.
	local mode: "Standard" | "Compact" = if compact then "Compact" else "Standard"
	local aspect = SchoolLayout.CardAspect[mode]
	local ch = math.max(0, top + mainH - y)
	local cw = ch * aspect
	if cw * 3 + gap * 2 > iw then
		cw = (iw - gap * 2) / 3
		ch = cw / aspect
	end
	ch = math.min(ch, if compact then 130 else 240)
	cw = ch * aspect
	local cards = {}
	for i = 1, 3 do
		table.insert(cards, rect(ix + (i - 1) * (cw + gap), y, cw, ch))
	end

	return {
		compact = compact,
		title = if titleH > 0 then rect(0, 0, w, titleH) else nil,
		banners = banners,
		emblem = math.floor(math.min(bannerH - (if compact then 8 else 50), bw * 0.6)), -- desktop: room for two lines under it
		preview = preview,
		name = name,
		line = line,
		description = description,
		traits = traits,
		ratings = ratings,
		cards = cards,
		cardMode = mode,
		later = later,
		explore = explore,
		choose = choose,
		text = text,
	}
end

return table.freeze(SchoolLayout)
