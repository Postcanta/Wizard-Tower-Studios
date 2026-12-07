--!strict
-- Inventory and equipment rules (G20). Owner: G. Works on a ProfileData; the server calls these, menus use them to
-- show what is allowed. Items: ItemConfig.

local ItemConfig = require("@game/ReplicatedStorage/Shared/Progression/ItemConfig")
local Profile = require("@game/ReplicatedStorage/Shared/Progression/Profile")

type ProfileData = Profile.ProfileData

local Inventory = {}

function Inventory.count(data: ProfileData, itemId: string): number
	return data.inventory[itemId] or 0
end

local function distinct(data: ProfileData): number
	local n = 0
	for _ in data.inventory do
		n += 1
	end
	return n
end

-- Adds up to `count` of an item. Returns how many were added: fewer if the stack is full, 0 for an unknown item or
-- a full inventory.
function Inventory.add(data: ProfileData, itemId: string, count: number): number
	local item = ItemConfig.get(itemId)
	if not item or count <= 0 or count ~= math.floor(count) then
		return 0
	end
	local have = data.inventory[itemId] or 0
	if have == 0 and distinct(data) >= ItemConfig.MaxDistinctItems then
		return 0
	end
	local added = math.min(count, item.maxStack - have)
	if added > 0 then
		data.inventory[itemId] = have + added
	end
	return added
end

-- Removes `count` of an item if there are that many. Unequips it if none are left.
function Inventory.remove(data: ProfileData, itemId: string, count: number): boolean
	local have = data.inventory[itemId] or 0
	if count <= 0 or count ~= math.floor(count) or have < count then
		return false
	end
	data.inventory[itemId] = if have == count then nil else have - count
	if have == count then
		for slot, equipped in data.equipped do
			if equipped == itemId then
				data.equipped[slot] = nil
			end
		end
	end
	return true
end

-- Whether the player could equip this item now, and why not.
function Inventory.canEquip(data: ProfileData, itemId: string): (boolean, string?)
	local item = ItemConfig.get(itemId)
	if not item then
		return false, "unknown item"
	end
	if not item.slot then
		return false, "not equipment"
	end
	if Inventory.count(data, itemId) == 0 then
		return false, "not owned"
	end
	if data.level < item.level then
		return false, `needs level {item.level}`
	end
	if item.school and item.school ~= data.school then
		return false, `{item.school} wizards only`
	end
	return true, nil
end

-- Equips an item in its slot, replacing what was there.
function Inventory.equip(data: ProfileData, itemId: string): (boolean, string?)
	local ok, reason = Inventory.canEquip(data, itemId)
	if not ok then
		return false, reason
	end
	local item = ItemConfig.get(itemId) :: ItemConfig.Item
	data.equipped[item.slot :: string] = itemId
	return true, nil
end

function Inventory.unequip(data: ProfileData, slot: string): boolean
	if data.equipped[slot] == nil then
		return false
	end
	data.equipped[slot] = nil
	return true
end

-- Sum of the equipped items' stats.
function Inventory.bonuses(data: ProfileData): { health: number, power: number }
	local total = { health = 0, power = 0 }
	for _, itemId in data.equipped do
		local item = ItemConfig.get(itemId)
		if item then
			total.health += item.stats.health or 0
			total.power += item.stats.power or 0
		end
	end
	return total
end

return table.freeze(Inventory)
