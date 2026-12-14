--!strict
-- A batch 6: the status framework's shared registry (StatusArt): every status has a place, a rank and a school skin,
-- and a round's events say how each status that ends in it ends.
local BattleState = require("../src/client/UI/BattleState")
local CardTheme = require("../src/shared/Art/CardTheme")
local CombatFixtures = require("@game/ReplicatedStorage/Shared/CombatFixtures")
local EffectPlan = require("../src/shared/Art/EffectPlan")
local Palette = require("../src/shared/Art/Palette")
local SpellConfig = require("../src/shared/Spells/SpellConfig")
local StatusArt = require("../src/shared/Art/StatusArt")
local StatusIcons = require("../src/shared/Art/StatusIcons")
local TelegraphArt = require("../src/shared/Art/TelegraphArt")
local fs = require("@lune/fs")

-- Every StatusKind in CombatTypes (keep in step with it).
local KINDS = {
	"Burn",
	"Shield",
	"Freeze",
	"Charm",
	"Weakness",
	"Mark",
	"Taunt",
	"Reflect",
	"Regen",
	"Interrupt",
	"Bond",
	"Vitality",
	"Focused", -- P16
	"Guarded",
	"Storm",
	"Vulnerable",
	"Hasted",
	"Delayed",
	"Momentum",
	"Evade",
	"Deflect",
}

local function spellWhere(test: (SpellConfig.Spell) -> boolean): SpellConfig.Spell
	for _, spell in SpellConfig.All do
		if test(spell) then
			return spell
		end
	end
	error("no such spell")
end

local function noteOf(notes: { StatusArt.Note }, targetId: string, status: string): StatusArt.Note?
	local found = nil
	for _, n in notes do
		if n.targetId == targetId and n.status == status then
			found = n
		end
	end
	return found
end

return function(T)
	T.test("A6: every status has a layer, a unique rank and a skin of a real school", function()
		local ranks: { [number]: string } = {}
		for _, kind in KINDS do
			local info = StatusArt.Statuses[kind]
			T.truthy(info ~= nil, `{kind} has an entry`)
			if info then
				T.truthy(ranks[info.rank] == nil, `{kind}'s rank {info.rank} is its own`)
				ranks[info.rank] = kind
				T.truthy(StatusArt.Skins[info.school] ~= nil, `{kind}'s school {info.school} has a skin`)
			end
		end
		local count = 0
		for _ in StatusArt.Statuses do
			count += 1
		end
		-- A batch 7: plus Charging, a boss charge's wind-up, drawn like a status but not one in the rules.
		local charging = StatusArt.Statuses.Charging
		T.truthy(charging ~= nil and charging.always == true, "Charging always shows")
		T.truthy(charging ~= nil and ranks[charging.rank] == nil, "Charging's rank is its own")
		T.equal(count, #KINDS + 1, "no entry for a status that doesn't exist")
		T.equal(#StatusArt.Order, #KINDS + 1)
		for i = 2, #StatusArt.Order do
			local a, b = StatusArt.Statuses[StatusArt.Order[i - 1]], StatusArt.Statuses[StatusArt.Order[i]]
			T.truthy(a.rank < b.rank, "Order runs most important first")
		end
		for school, skin in StatusArt.Skins do
			for _, name in { skin.color, skin.glow, skin.accent } do
				T.truthy(Palette.Hex[name] ~= nil, `{school}'s skin color {name} is in the palette`)
			end
		end
		T.truthy(StatusArt.skinOf("NoSuchSchool") ~= nil, "a new school gets a plain skin until it has its own")
	end)

	T.test("A6: a status shows while it is on (no amount needed for a freeze, taunt or ward)", function()
		T.truthy(StatusArt.shows({ kind = "Freeze", amount = 0, turnsLeft = 1 }))
		T.truthy(StatusArt.shows({ kind = "Taunt", amount = 0, turnsLeft = 2 }))
		T.truthy(StatusArt.shows({ kind = "Evade", amount = 0, turnsLeft = 1 }))
		T.truthy(StatusArt.shows({ kind = "Deflect", amount = 0, turnsLeft = 1 }))
		T.truthy(StatusArt.shows({ kind = "Charm", amount = 40 }))
		T.truthy(StatusArt.shows({ kind = "Storm", amount = 1, turnsLeft = 3 }))
		T.truthy(not StatusArt.shows({ kind = "Charm", amount = 0 }), "a used-up charm shows nothing")
		T.truthy(not StatusArt.shows({ kind = "Shield", amount = 0 }), "a broken shield shows nothing")
		T.truthy(not StatusArt.shows({ kind = "Reflect", amount = 0 }), "a spent mirror shows nothing")
		T.truthy(not StatusArt.shows({ kind = "Momentum", amount = 0 }), "no charges, nothing circling")
	end)

	T.test("A6: a round's events say who placed each status and how the ones that end end", function()
		local hit = spellWhere(function(spell)
			return spell.school == "Ember" and StatusArt.dealsDamage(spell)
		end)
		local quiet = spellWhere(function(spell)
			return spell.school == "Glacier" and not StatusArt.dealsDamage(spell)
		end)
		local notes = StatusArt.notes({
			{ kind = "SpellCast", casterId = "P2", spellId = quiet.id, targetId = "P1" },
			{ kind = "StatusApplied", targetId = "E1", status = "Freeze", amount = 0, turns = 1 },
			{ kind = "StatusApplied", targetId = "E2", status = "Freeze", amount = 0, turns = 0 },
			{ kind = "ShieldGained", targetId = "P1", amount = 80 },
			{ kind = "SpellCast", casterId = "P1", spellId = hit.id, targetId = "E1" },
			{ kind = "StatusApplied", targetId = "E1", status = "Burn", amount = 20, turns = 2 },
			{ kind = "Damage", sourceId = "E3", targetId = "P1", amount = 0, absorbed = 80 },
			{ kind = "StatusTick", targetId = "E3", status = "Mark", amount = 50 },
			{ kind = "StatusTick", targetId = "E3", status = "Burn", amount = 20 },
			{ kind = "Dispelled", targetId = "P2", shield = 0, charm = 40 },
			{ kind = "Cleansed", sourceId = "P2", targetId = "P1", burns = 1, weakness = 25, freeze = true },
			{ kind = "Reaction", reaction = "ThermalShatter", sourceId = "P1", targetId = "E1" },
		} :: { any })
		local freeze = noteOf(notes, "E1", "Freeze")
		T.truthy(noteOf(notes, "E2", "Freeze") == nil, "a freeze shrugged off places nothing")
		T.truthy(freeze ~= nil and freeze.what == "Broken", "the shatter breaks the freeze it placed")
		T.truthy(notes[1].what == "Applied" and notes[1].school == "Glacier", "the freeze is in its caster's school")
		local shield = noteOf(notes, "P1", "Shield")
		T.truthy(shield ~= nil and shield.what == "Broken", "a hit that eats the shield breaks it")
		local charm = noteOf(notes, "P1", "Charm")
		T.truthy(charm ~= nil and charm.what == "Used", "a damaging spell spends its caster's charm")
		T.truthy(noteOf(notes, "P2", "Weakness") == nil, "a spell with no damage spends nothing")
		local burn = notes[5] -- after the freeze, the shield and the charm and weakness the hit spends
		T.truthy(burn.status == "Burn" and burn.what == "Applied" and burn.school == "Ember")
		T.equal((noteOf(notes, "E3", "Mark") :: any).what, "Used", "a mark goes off")
		T.truthy(noteOf(notes, "E3", "Burn") == nil, "a burn burning is not an ending")
		T.equal((noteOf(notes, "P2", "Charm") :: any).what, "Broken", "a dispel breaks a charm")
		T.equal((noteOf(notes, "P1", "Freeze") :: any).what, "Broken", "a cleanse thaws a coming freeze")
		T.equal((noteOf(notes, "P1", "Delayed") :: any).what, "Broken")
	end)

	T.test("A6: the screen spends a charm and weakness as the damaging spell goes", function()
		local hit = spellWhere(function(spell)
			return StatusArt.dealsDamage(spell)
		end)
		local quiet = spellWhere(function(spell)
			return not StatusArt.dealsDamage(spell)
		end)
		local state = BattleState.new()
		local snapshot = CombatFixtures.planningSnapshot()
		local me = snapshot.participants[1]
		table.insert(me.statuses, { kind = "Charm", amount = 40 })
		table.insert(me.statuses, { kind = "Weakness", amount = 25 })
		BattleState.applySnapshot(state, snapshot)
		local start = (snapshot.phaseDeadline :: number) - 20
		local enemy = snapshot.participants[#snapshot.participants]
		BattleState.applyPresentation(
			state,
			{
				battleId = snapshot.battleId,
				round = snapshot.round,
				events = {
					{ kind = "SpellCast", casterId = me.id, spellId = quiet.id, targetId = me.id },
					{ kind = "SpellCast", casterId = me.id, spellId = hit.id, targetId = enemy.id },
				},
			} :: any,
			start
		)
		local function amounts(t: number): (number, number)
			local shown = BattleState.shownSnapshot(state, t) :: any
			local charm, weakness = 0, 0
			for _, p in shown.participants do
				if p.id == me.id then
					for _, status in p.statuses do
						if status.kind == "Charm" then
							charm = status.amount
						elseif status.kind == "Weakness" then
							weakness = status.amount
						end
					end
				end
			end
			return charm, weakness
		end
		local charm, weakness = amounts(start - 1)
		T.truthy(charm == 40 and weakness == 25, "both on before the round plays")
		charm, weakness = amounts(start + 60)
		T.truthy(charm == 0 and weakness == 0, "both spent once the damaging spell has gone")
	end)

	T.test("A6: a stun shows on screen from when it lands until its spell fizzles", function()
		local state = BattleState.new()
		local snapshot = CombatFixtures.planningSnapshot()
		BattleState.applySnapshot(state, snapshot)
		local enemy = snapshot.participants[#snapshot.participants]
		local events: { any } = {
			{ kind = "StatusApplied", targetId = enemy.id, status = "Interrupt", amount = 0, turns = 1 },
			{ kind = "StatusTick", targetId = enemy.id, status = "Interrupt", amount = 0 },
		}
		local _, _, landsAt = EffectPlan.plan(events)
		local start = (snapshot.phaseDeadline :: number) - 20
		BattleState.applyPresentation(
			state,
			{ battleId = snapshot.battleId, round = snapshot.round, events = events } :: any,
			start
		)
		local function stunned(t: number): boolean
			local shown = BattleState.shownSnapshot(state, t) :: any
			for _, p in shown.participants do
				if p.id == enemy.id then
					for _, status in p.statuses do
						if status.kind == "Interrupt" then
							return true
						end
					end
				end
			end
			return false
		end
		T.truthy(not stunned(start - 1), "not before it lands")
		T.truthy(stunned(start + (landsAt[1] + landsAt[2]) / 2), "stunned once it lands")
		T.truthy(not stunned(start + landsAt[2] + 0.01), "gone when the spell fizzles")
		local notes = StatusArt.notes(events)
		T.equal(notes[#notes].what, "Used", "and it ends spent, not run out")
	end)

	T.test(
		"A6: every status has its own icon cell, in the art source's order, on a sheet Roblox takes whole",
		function()
			local used: { [number]: string } = {}
			for _, kind in KINDS do
				local slot = StatusIcons.Slots[kind]
				if kind == "Focused" then -- P16: on the second sheet
					T.equal(StatusIcons.Slots2.Focused, 0)
					local o2 = string.match(fs.readFile("art/vfx/status-icons/icon_spec.py"), "ORDER2 = %[(.-)%]") or ""
					T.equal(string.match(o2, '"(%a+)"'), "Focused", "icon_spec.py ORDER2 starts with Focused")
					continue
				end
				T.truthy(slot ~= nil, `{kind} has an icon`)
				if slot then
					T.truthy(used[slot] == nil, `{kind}'s slot {slot} is its own`)
					used[slot] = kind
					local x, y = StatusIcons.cell(kind)
					T.truthy(x ~= nil and y ~= nil and (x :: number) + StatusIcons.Cell <= StatusIcons.Size, kind)
					T.truthy((y :: number) + StatusIcons.Cell <= StatusIcons.Size, kind)
				end
			end
			T.truthy(StatusIcons.Size <= 1024, "Roblox keeps images up to 1024 px whole")
			-- icon_spec.ORDER (the art) lists the same slots.
			local source = fs.readFile("art/vfx/status-icons/icon_spec.py")
			local list = string.match(source, "ORDER = %[(.-)%]") or ""
			local index = 0
			for name in string.gmatch(list, '"(%a+)"') do
				T.equal(StatusIcons.Slots[name], index, `{name} sits in the same slot in icon_spec.py`)
				index += 1
			end
			T.equal(
				index,
				#KINDS + 4,
				"A batch 7: the four intents and Charging fill the last row (P16: Focused is on sheet 2)"
			)
			for intent, icon in TelegraphArt.Icons do
				T.truthy(StatusIcons.Slots[icon] ~= nil, `{intent}'s icon {icon} has a cell`)
			end
			local burn = StatusIcons.get("Burn")
			T.truthy(burn ~= nil, "the sheet is uploaded")
			if burn then
				T.equal(burn.image, "rbxassetid://116060024763564") -- A batch 7: the v2 sheet
				T.equal(burn.x, 200)
				T.equal(burn.y, 0)
				T.equal(burn.size, 200)
			end
			T.equal(StatusIcons.get("Nothing"), nil, "a status without an icon gets words only")
		end
	)

	T.test("P8g: the card icons have their own cells on a second sheet, in the cutter's order", function()
		local used: { [number]: string } = {}
		for kind, slot in StatusIcons.CardSlots do
			T.truthy(used[slot] == nil, `{kind}'s slot {slot} is its own`)
			used[slot] = kind
			T.truthy(StatusIcons.Slots[kind] == nil, `{kind} is not also a status icon`)
			local x, y = StatusIcons.cardCell(kind)
			T.truthy(x ~= nil and y ~= nil, kind)
			T.truthy((x :: number) + StatusIcons.Cell <= StatusIcons.Size, kind)
			T.truthy((y :: number) + StatusIcons.Cell <= StatusIcons.CardSheetHeight, kind)
		end
		local source = fs.readFile("art/vfx/status-icons/build_card_icons.py")
		local list = string.match(source, "ORDER = %[(.-)%]") or ""
		local index = 0
		for name in string.gmatch(list, '"(%a+)"') do
			T.equal(StatusIcons.CardSlots[name], index, `{name} sits in the same slot in build_card_icons.py`)
			index += 1
		end
		T.equal(index, 10, "the ten icons of the user's art")
		for target, mark in CardTheme.Targets do
			T.truthy(StatusIcons.CardSlots[mark.icon] ~= nil, `{target}'s icon {mark.icon} has a cell`)
		end
		local energy = StatusIcons.get("Energy")
		T.truthy(energy ~= nil, "the card sheet is uploaded")
		if energy then
			T.equal(energy.image, "rbxassetid://120496360215076")
			T.equal(energy.x, 600)
			T.equal(energy.y, 0)
		end
		local any = StatusIcons.get("TargetAny")
		T.equal(if any then any.y else -1, 200, "the second row")
	end)
end
