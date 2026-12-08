--[[
	Loadout (server): player state, kits, ammo and reloads. Authoritative ammo lives here.
]]

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local RS = game:GetService("ReplicatedStorage")

local Gunplay = RS:WaitForChild("Gunplay")
local Config = require(Gunplay.Config)
local Weapons = require(Gunplay.Weapons)
local Kits = require(Gunplay.Kits)

local Remotes = Gunplay.Remotes

local Loadout = {}
Loadout.State = {} :: { [Player]: any }

local TeamFor = {}

function Loadout.setupTeams()
	for key, fac in pairs(Config.Factions) do
		local team = Teams:FindFirstChild(fac.Name)
		if not team then
			team = Instance.new("Team")
			team.Name = fac.Name
			team.TeamColor = fac.TeamColor
			team.AutoAssignable = false
			team.Parent = Teams
		end
		team:SetAttribute("Faction", key)
		TeamFor[key] = team
	end
end

function Loadout.teamOf(faction: string)
	return TeamFor[faction]
end

function Loadout.get(player: Player)
	local st = Loadout.State[player]
	if not st then
		st = {
			Faction = nil,
			Kit = nil,
			Weapons = {},
			Equipped = 1,
			BusyUntil = 0,
			Shots = {},
			Mounted = nil,
			DiedAt = 0,
			LastKitChange = 0,
			Choice = {}, -- [kitId] = { Primary = id?, Secondary = id? }, applied at the next deploy
		}
		Loadout.State[player] = st
	end
	return st
end

function Loadout.newWeaponState(id: string, kit)
	local w = Weapons.get(id)
	local ws = { Id = id, Loaded = w.MagSize, LastShot = 0, Mags = {}, Rounds = 0 }
	local mult = (kit and kit.MagMult) or 1
	if w.Reload.Style == "Revolver" then
		ws.Rounds = math.max(w.MagSize, math.floor((w.SpareRounds or 24) * mult + 0.5))
	elseif w.SpareMags ~= math.huge then
		local n = math.max(1, math.floor((w.SpareMags or 3) * mult + 0.5))
		for _ = 1, n do
			table.insert(ws.Mags, w.MagSize)
		end
	else
		ws.Infinite = true
	end
	-- under-barrel launcher (FE1112): its own single shell plus spares
	local gl = w.Launcher and Weapons.get(w.Launcher)
	if gl then
		ws.GL = { Id = w.Launcher, Loaded = gl.MagSize, Spare = math.floor((gl.SpareRounds or 3) * mult + 0.5), LastShot = 0 }
	end
	return ws
end

function Loadout.giveKit(player: Player)
	local st = Loadout.get(player)
	local kit = st.Kit
	st.Weapons = {}
	if kit then
		local primary, secondary = Kits.weapons(kit, st.Choice[kit.Id])
		st.Weapons[1] = Loadout.newWeaponState(primary, kit)
		if secondary then
			st.Weapons[2] = Loadout.newWeaponState(secondary, kit)
		end
	end
	st.Equipped = 1
	st.BusyUntil = 0
	st.Shots = {}
	st.Mounted = nil
end

function Loadout.snapshot(player: Player)
	local st = Loadout.get(player)
	local list = {}
	for i, ws in ipairs(st.Weapons) do
		list[i] = { Id = ws.Id, Loaded = ws.Loaded, Mags = table.clone(ws.Mags), Rounds = ws.Rounds,
			GL = ws.GL and { Id = ws.GL.Id, Loaded = ws.GL.Loaded, Spare = ws.GL.Spare } or nil }
	end
	return {
		Faction = st.Faction,
		KitId = st.Kit and st.Kit.Id,
		KitName = st.Kit and st.Kit.Name,
		Medic = st.Kit and st.Kit.Medic or false,
		Equipped = st.Equipped,
		Weapons = list,
		Choice = st.Choice,
	}
end

function Loadout.sync(player: Player)
	Remotes.Loadout:FireClient(player, Loadout.snapshot(player))
end

function Loadout.current(player: Player)
	local st = Loadout.get(player)
	return st.Weapons[st.Equipped], st
end

-- Reload: kind "mag" swaps magazines; revolvers load one round per request.
function Loadout.reload(player: Player)
	local st = Loadout.get(player)
	local ws = st.Weapons[st.Equipped]
	if not ws then
		return
	end
	local now = os.clock()
	if now < st.BusyUntil - 0.1 then
		return
	end
	local w = Weapons.get(ws.Id)
	if w.Reload.Style == "Revolver" then
		if ws.Loaded >= w.MagSize or ws.Rounds <= 0 then
			return Loadout.sync(player)
		end
		ws.Loaded += 1
		ws.Rounds -= 1
		st.BusyUntil = now + w.Reload.PerRound * 0.7
	else
		local tactical = ws.Loaded > 0
		local chambered = (tactical and w.ChamberPlusOne and not w.OpenBolt) and 1 or 0
		if ws.Infinite then
			ws.Loaded = w.MagSize + chambered
		else
			if #ws.Mags == 0 then
				return Loadout.sync(player)
			end
			table.sort(ws.Mags, function(a, b)
				return a > b
			end)
			local inMag = ws.Loaded - chambered
			if inMag >= ws.Mags[1] then
				return Loadout.sync(player) -- nothing fuller to swap to
			end
			local newMag = table.remove(ws.Mags, 1)
			if inMag > 0 then
				table.insert(ws.Mags, inMag)
			end
			ws.Loaded = newMag + chambered
		end
		local duration = tactical and w.Reload.Tactical or w.Reload.Empty
		st.BusyUntil = now + duration * 0.8
	end
	Loadout.sync(player)
end

-- Launcher reload: tip the tube open, load one shell.
function Loadout.reloadLauncher(player: Player)
	local st = Loadout.get(player)
	local ws = st.Weapons[st.Equipped]
	local gl = ws and ws.GL
	if not gl then
		return
	end
	local now = os.clock()
	if now < st.BusyUntil - 0.1 then
		return
	end
	local g = Weapons.get(gl.Id)
	if gl.Loaded >= g.MagSize or gl.Spare <= 0 then
		return Loadout.sync(player)
	end
	gl.Loaded += 1
	gl.Spare -= 1
	st.BusyUntil = now + g.Reload.Time * 0.8
	Loadout.sync(player)
end

function Loadout.equip(player: Player, slot: number)
	local st = Loadout.get(player)
	if not st.Weapons[slot] or st.Mounted then
		return
	end
	if slot ~= st.Equipped then
		st.Equipped = slot
		local w = Weapons.get(st.Weapons[slot].Id)
		st.BusyUntil = os.clock() + w.Draw * 0.7
	end
	local char = player.Character
	if char then
		char:SetAttribute("Weapon", st.Weapons[slot].Id)
	end
end

function Loadout.setFaction(player: Player, faction: string)
	local st = Loadout.get(player)
	st.Faction = faction
	st.Kit = Kits.find(faction, "Rifleman")
	player.Team = TeamFor[faction]
	player:SetAttribute("Faction", faction)
	player:SetAttribute("Role", "Rifleman")
end

-- Deploy-screen weapon pick for one role; takes effect at the next deploy.
function Loadout.chooseWeapon(player: Player, kitId, slot, weaponId)
	local st = Loadout.get(player)
	if typeof(kitId) ~= "string" or typeof(weaponId) ~= "string" or (slot ~= "Primary" and slot ~= "Secondary") then
		return
	end
	local kit = st.Faction and Kits.find(st.Faction, kitId)
	if not kit or not table.find(slot == "Primary" and kit.Primaries or kit.Secondaries, weaponId) then
		return
	end
	local c = st.Choice[kitId] or {}
	c[slot] = weaponId
	st.Choice[kitId] = c
	Loadout.sync(player)
end

function Loadout.setKit(player: Player, kit)
	local st = Loadout.get(player)
	st.Kit = kit
	player:SetAttribute("Role", kit.Id)
end

return Loadout
