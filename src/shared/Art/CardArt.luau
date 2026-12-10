--!strict
-- P8f: spell card illustrations. Owner: A. Maps a spell id to an AssetRegistry image key; a spell without its own
-- picture uses its school's (CardArt<School>), and a school without one gets the card's drawn placeholder (the school
-- motif on its colors). Art is cropped to the card's art window (ArtAspect, width / height), never stretched, and
-- nothing is written over it. To add a picture: register the image in AssetRegistry, add its key here; no UI change.

local AssetRegistry = require("./AssetRegistry")

local CardArt = {}

CardArt.ArtAspect = 1.25 -- the art window's width / height on the standard card; draw new art at 1000 x 800

-- spell id -> AssetRegistry key. Empty until illustrations are approved and uploaded.
CardArt.Spells = table.freeze({} :: { [string]: string })

export type Art = {
	image: string?, -- content id, nil: draw the placeholder
	source: "Spell" | "School" | "Placeholder",
}

function CardArt.schoolKey(school: string): string
	return `CardArt{school}`
end

function CardArt.get(spellId: string, school: string): Art
	local key = CardArt.Spells[spellId]
	local image = if key then AssetRegistry.contentId(key) else nil
	if image then
		return { image = image, source = "Spell" }
	end
	image = AssetRegistry.contentId(CardArt.schoolKey(school))
	if image then
		return { image = image, source = "School" }
	end
	return { image = nil, source = "Placeholder" }
end

-- Spells still drawing a placeholder or their school's picture (for docs and the art to-do list).
function CardArt.missing(spells: { { id: string, school: string } }): { string }
	local out = {}
	for _, spell in spells do
		if CardArt.get(spell.id, spell.school).source ~= "Spell" then
			table.insert(out, spell.id)
		end
	end
	return out
end

return table.freeze(CardArt)
